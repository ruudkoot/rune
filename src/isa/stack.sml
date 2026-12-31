(* The stack bytecode of runevm-stack (runtime/stack), in the language of
   src/isa/isa.sml. An opcode's number is its
   place in this list, from 0. docs/bytecode.md says what each does; the
   loader of the VM checks the operands by their kinds; the body of each is
   its case of the interpreter's loop (runtime/stack/interp_cases.h, which runeisa
   writes). *)
structure StackIsa =
struct
  open Isa

  (* The version of the layout of an .rbc (docs/bytecode.md), which changes
     when the layout does; what the instructions are is the fingerprint
     IsaGen works out from them, which the file carries beside it. *)
  val rbcVersion = 6

  (* A body that is not shared is written in the words of the loop
     (runtime/stack/interp.c), which keeps the stack pointer, the frame's base, the pc
     and the count of instructions in its own variables:
     * PUSH(v), POP(), TOP(k) (the k-th from the top, which can be written)
       and LOCALV(l) (local l of the frame, which can be written) use the
       stack; the loader has made room for the deepest the function goes
       (Function.maxstack), so PUSH does not check;
     * FRAME is the frame, PC the pc of the next instruction and JUMP_TO(o)
       goes to o;
     * SYNC() gives the VM what the loop keeps, before what reads it -- the
       collector, a raise, a primitive, a frame pushed -- and RELOAD() takes
       it back after what may have changed it;
     * POLL() raises the user's interrupt where one waits (VM.interrupt),
       at a call before it does anything, and a limit the program catches
       that waits (vm_limit_due); POLL_BACK() the user's interrupt alone, at
       a jump back;
     * FATAL(...) and EXPECT(v, kind, what) stop the program where it is.
     A shared body (sharedBody) is a function of runtime/stack/ops.h, and is
     written against the VM itself (vm_push, vm_pop,
     vm_top); the loop gives it the VM's state first and takes it back
     after. *)

  (* What CALL and TAILCALL share: the closure and its function checked; a
     closure of more parameters than one, or a partial application, the
     general path's (D15 C: stack_apply, runtime/stack/isa_stack.c), the
     closure and the argument back on the stack for it. Its parameters are
     not tested (item 24, option 1): field 0 is a function in a closure of
     one alone, a closure of more holding CLOSURE_NARY of it (ARITY) and a
     partial application -1, both negative, which the check of the index
     finds. *)
  fun callee tail =
    ["POLL();",
     "Value arg = POP();",
     "Value cv = POP();",
     "Obj *c = EXPECT(cv, K_CLOSURE, \"closure in call\");",
     "int64_t fidx = val_imm(obj_field(c, 0));",
     "if (fidx < 0) { PUSH(cv); PUSH(arg); APPLY(1, " ^ tail ^ "); }",
     "if ((uint64_t)fidx >= p->nfuncs) FATAL(\"bad function index\");",
     "Function *fn = &p->funcs[fidx];"]
  (* and the callee's frame at `at`: room for its locals and its deepest
     stack, local 0 the argument, the others unit, and its code entered *)
  val enter =
    ["size_t need = at + fn->nlocals + fn->maxstack;",
     "if (need > vm->stack_cap) vm_grow_stack(vm, need);",
     "Value *slot = vm->stack + at;",
     "slot[0] = arg;",
     "for (uint32_t i = 1; i < fn->nlocals; i++) slot[i] = mk_unit();",
     "ENTER(slot, fn);"]

  val instructions : instruction list =
    [inst ("HALT", [], (Fixed 0, 0), Halt, "Stop execution.")
       ["SYNC();",
        "return 0;"],
     inst ("CONST", [("k", Constant)], (Fixed 0, 1), Next, "Push constant pool entry k.")
       ["PUSH(p->consts[a]);"],
     inst ("INT", [("i", Immediate)], (Fixed 0, 1), Next, "Push the small integer i.")
       ["PUSH(mk_int(a));"],
     inst ("UNIT", [], (Fixed 0, 1), Next, "Push unit.")
       ["PUSH(mk_unit());"],
     inst ("CON0", [("t", Tag)], (Fixed 0, 1), Next, "Push the nullary constructor with tag t.")
       ["PUSH(mk_con0(a));"],
     inst ("LOCAL", [("l", Local)], (Fixed 0, 1), Next, "Push local slot l of the current frame.")
       ["PUSH(LOCALV(a));"],
     inst ("SETLOCAL", [("l", Local)], (Fixed 1, 0), Next, "Pop the top of stack into local slot l.")
       ["LOCALV(a) = POP();"],
     inst ("ENV", [("e", EnvSlot)], (Fixed 0, 1), Next, "Push slot e of the current closure's environment.")
       ["Obj *c = FRAME->closure;",
        "if (!c || (uint32_t)a + 1 >= obj_len(c)) FATAL(\"environment slot %d out of range\", a);",
        "PUSH(obj_field(c, a + 1));"],
     inst ("SELF", [], (Fixed 0, 1), Next, "Push the currently executing closure.")
       ["if (!FRAME->closure) FATAL(\"SELF outside a closure\");",
        "PUSH(mk_ptr(FRAME->closure));"],
     inst ("GLOBAL", [("g", Global)], (Fixed 0, 1), Next, "Push global g.")
       ["if (!p->global_set[a]) FATAL(\"global %d read before initialization\", a);",
        "PUSH(p->globals[a]);"],
     inst ("SETGLOBAL", [("g", Global)], (Fixed 1, 0), Next, "Pop the top of stack into global g.")
       ["p->globals[a] = POP();",
        "p->global_set[a] = 1;"],
     inst ("POP", [], (Fixed 1, 0), Next, "Discard the top of stack.")
       ["(void)POP();"],
     sharedBody
       (inst ("TUPLE", [("n", Count)], (OperandValue 0, 1), Next, "Pop n values (first pushed is field 0) and push a tuple.")
          ["if (a == 0) { vm_push(vm, mk_unit()); return; }",
           "if ((size_t)a > vm->sp) vm_fatal(vm, \"stack underflow\");",
           "Obj *t = vm_alloc_fields(vm, K_TUPLE, 0, (uint32_t)a);",
           "Value *f = obj_fields(t);",
           "for (int32_t i = 0; i < a; i++) f[i] = vm->stack[vm->sp - (size_t)a + (size_t)i];",
           "vm->sp -= (size_t)a;",
           "vm_push(vm, mk_ptr(t));"]),
     inst ("SELECT", [("i", Field)], (Fixed 1, 1), Next, "Pop a tuple and push its field i.")
       ["Value v = POP();",
        "Obj *t = EXPECT(v, K_TUPLE, \"tuple\");",
        "if ((uint32_t)a >= obj_len(t)) FATAL(\"tuple index %d out of range\", a);",
        "PUSH(obj_field(t, a));"],
     sharedBody
       (inst ("CON", [("t", Tag)], (Fixed 1, 1), Next, "Pop a value and push constructor t applied to it.")
          ["Obj *c = vm_alloc_fields(vm, K_CON, (uint16_t)a, 1);",
           "obj_fill_field(c, 0, *vm_top(vm, 0));",
           "*vm_top(vm, 0) = mk_ptr(c);"]),
     inst ("DECON", [("t", Tag)], (Fixed 1, 1), Next,
           "Pop a constructor value, of tag t, and push its argument; runevm-stack --checked stops where the tag is another.")
       ["Value v = POP();",
        "Obj *c = EXPECT(v, K_CON, \"constructor with argument\");",
        "/* the tag is not tested but --checked (decision D14): a match that",
        "   names every constructor of a datatype leaves the last untested */",
        "if (p->checked && obj_contag(c) != a) FATAL(\"DECON of a constructor of tag %d where %d is wanted\", (int)obj_contag(c), (int)a);",
        "PUSH(obj_field(c, 0));"],
     inst ("CONTAG", [], (Fixed 1, 1), Next, "Pop a constructor value and push its tag as an int.")
       ["Value v = POP();",
        "if (val_is(v, T_CON0)) PUSH(mk_int(val_imm(v)));",
        "else if (val_is(v, T_PTR) && obj_kind(val_ptr(v)) == K_CON) PUSH(mk_int(obj_contag(val_ptr(v))));",
        "else FATAL(\"CONTAG on non-constructor\");"],
     sharedBody
       (inst ("CLOSURE", [("f", Function), ("n", Count)], (OperandValue 1, 1), Next,
              "Pop n values (first pushed is env slot 0) into a new closure of function f.")
          ["if ((size_t)b > vm->sp) vm_fatal(vm, \"stack underflow\");",
           "Obj *c = vm_alloc_fields(vm, K_CLOSURE, 0, (uint32_t)b + 1);",
           "Value *f = obj_fields(c);",
           "f[0] = mk_int(a);",
           "for (int32_t i = 0; i < b; i++) f[i + 1] = vm->stack[vm->sp - (size_t)b + (size_t)i];",
           "vm->sp -= (size_t)b;",
           "vm_push(vm, mk_ptr(c));"]),
     sharedBody
       (inst ("SETENV", [("e", EnvSlot)], (Fixed 2, 0), Next, "Pop value v, pop closure c, and set c.env[e] := v.")
          ["Value v = vm_pop(vm);",
           "Value cv = vm_pop(vm);",
           "Obj *c = vm_expect_obj(vm, cv, K_CLOSURE, \"closure\");",
           "if ((uint32_t)a + 1 >= obj_len(c)) vm_fatal(vm, \"environment slot %d out of range\", a);",
           "obj_set_field(vm, c, a + 1, v);"]),
     inst ("CALL", [], (Fixed 2, 1), Call,
           "Pop argument, pop closure, and call it; a closure of more parameters, or a partial application, is the general path's (D15 C).")
       (callee "0"
        @ ["size_t at = (size_t)(sp - vm->stack);",
           "vm_push_frame(vm, (uint32_t)fidx, c, PC, at);"]
        @ enter),
     inst ("TAILCALL", [], (Fixed 2, 0), TailCall, "Like CALL but the current frame is replaced.")
       (callee "1"
        @ ["size_t at = FRAME->base;",
           "FRAME->func = (uint32_t)fidx;",
           "FRAME->closure = c;"]
        @ enter),
     inst ("RET", [], (Fixed 1, 0), Return, "Return the top of stack to the caller.")
       ["Value v = POP();",
        "if (vm->callback_depth && vm_frame_id(vm) == vm->callback_frame) { vm->callback_result = v; SYNC(); return 3; }",
        "size_t at = FRAME->base;",
        "uint32_t back = FRAME->ret_pc;",
        "if (vm->fp == 0) { sp = vm->stack + at; PUSH(v); JUMP_TO(back); SYNC(); return 0; }",
        "vm_frame_pop(vm);",
        "sp = vm->stack + at;",
        "PUSH(v);",
        "RETURN_TO(back);"],
     inst ("JUMP", [("o", Label)], (Fixed 0, 0), Jump, "Jump to absolute code offset o.")
       ["if ((uint32_t)a < PC) { POLL_BACK(); }   /* a jump back is a loop's */",
        "JUMP_TO(a);"],
     inst ("JUMPIFNOT", [("o", Label)], (Fixed 1, 0), Branch, "Pop a bool; jump to o if it is false.")
       ["Value v = POP();",
        "if (!val_is(v, T_CON0)) FATAL(\"JUMPIFNOT on non-bool\");",
        "if (val_imm(v) == 0) JUMP_TO(a);"],
     inst ("JUMPIF", [("o", Label)], (Fixed 1, 0), Branch, "Pop a bool; jump to o if it is true.")
       ["Value v = POP();",
        "if (!val_is(v, T_CON0)) FATAL(\"JUMPIF on non-bool\");",
        "if (val_imm(v) != 0) JUMP_TO(a);"],
     withHandlers Installs
       (inst ("PUSHHANDLER", [("o", HandlerLabel)], (Fixed 0, 0), Next,
              "Install an exception handler whose code starts at o.")
          ["SYNC();",
           "vm_push_handler(vm, (uint32_t)a);"]),
     withHandlers Removes
       (inst ("POPHANDLER", [], (Fixed 0, 0), Next, "Remove the innermost exception handler.")
          ["if (vm->hp == 0) FATAL(\"POPHANDLER with no handler\");",
           "vm->hp--;"]),
     raising
       (inst ("RAISE", [], (Fixed 1, 0), Raise, "Pop an exception value and raise it.")
          ["Value v = POP();",
           "if (!val_is(v, T_PTR) || obj_kind(val_ptr(v)) != K_EXN) FATAL(\"RAISE of non-exception\");",
           "SYNC();",
           "vm_raise(vm, v);",
           "RELOAD();"]),
     sharedBody
       (inst ("NEWEXN", [("k", StringConstant)], (Fixed 0, 1), Next,
              "Create a fresh exception constructor named by string constant k.")
          ["Obj *c = vm_alloc_fields(vm, K_EXNCON, 0, 1);",
           "obj_fill_field(c, 0, p->consts[a]);",
           "vm_push(vm, mk_ptr(c));"]),
     inst ("BUILTINEXN", [("i", BuiltinExn)], (Fixed 0, 1), Next,
           "Push builtin exception constructor i (see docs/bytecode.md).")
       ["PUSH(mk_ptr(vm->shared->builtin_exns[a]));"],
     sharedBody
       (inst ("MKEXN", [], (Fixed 2, 1), Next, "Pop payload, pop exception constructor, push the exception value.")
          ["if (vm->sp < 2) vm_fatal(vm, \"stack underflow\");",
           "Obj *e = vm_alloc_fields(vm, K_EXN, 0, 2);",
           "Value con = vm->stack[vm->sp - 2];",
           "if (!val_is(con, T_PTR) || obj_kind(val_ptr(con)) != K_EXNCON) vm_fatal(vm, \"MKEXN on non-constructor\");",
           "obj_fill_field(e, 0, con);",
           "obj_fill_field(e, 1, vm->stack[vm->sp - 1]);",
           "vm->sp -= 2;",
           "vm_push(vm, mk_ptr(e));"]),
     inst ("EXNCON", [], (Fixed 1, 1), Next, "Pop an exception value and push its constructor.")
       ["Value v = POP();",
        "Obj *e = EXPECT(v, K_EXN, \"exception\");",
        "PUSH(obj_field(e, 0));"],
     inst ("EXNARG", [], (Fixed 1, 1), Next, "Pop an exception value and push its payload.")
       ["Value v = POP();",
        "Obj *e = EXPECT(v, K_EXN, \"exception\");",
        "PUSH(obj_field(e, 1));"],
     raising
       (inst ("PRIM", [("p", Primitive)], (ArityOf 0, 1), Next,
              "Invoke primitive p; pops its arguments and pushes the result.")
          ["SYNC();",
           "/* A primitive that says PRIM_NEW_WORLD has put another program",
           "   here (Runtime.restore), whose frames have no room yet for what",
           "   the loop pushes: it is made, the count is that world's, and",
           "   RELOAD takes its code again, and the pc with it. */",
           "int r = prim_table[a](vm);",
           "if (r == PRIM_NEW_WORLD) make_room(vm);",
           "if (r == PRIM_NEW_WORLD || a == PRIM_foreign || a == PRIM_address_call) count = vm->instructions; /* (bounded callbacks executed instructions) */",
           "RELOAD();"]),
     inst ("JUMPIFNOTTAG", [("o", Label), ("t", Tag)], (Fixed 1, 0), Branch,
           "Pop a constructor value; jump to o unless its tag is t.")
       ["/* CONTAG; INT t; PRIM poly_eq; JUMPIFNOT o, the test of a match",
        "   against a constructor, in one */",
        "Value v = POP();",
        "int64_t tag = 0;",
        "if (val_is(v, T_CON0)) tag = val_imm(v);",
        "else if (val_is(v, T_PTR) && obj_kind(val_ptr(v)) == K_CON) tag = obj_contag(val_ptr(v));",
        "else FATAL(\"JUMPIFNOTTAG on non-constructor\");",
        "if (tag != b) JUMP_TO(a);"],
     inst ("TEELOCAL", [("l", Local)], (Fixed 1, 1), Next,
           "Store the top of stack into local slot l and leave it there: SETLOCAL l; LOCAL l in one.")
       ["LOCALV(a) = TOP(0);"],
     inst ("CALLK", [("f", Function), ("n", Count)], (OperandValue 1, 1), Call,
           "Call function f, known, with the n values on top of the stack, which become its locals 0 to n-1; no closure.")
       ["POLL();",
        "Function *fn = &p->funcs[a];",
        "size_t at = (size_t)(sp - vm->stack) - (size_t)b;",
        "vm_push_frame(vm, (uint32_t)a, NULL, PC, at);",
        "size_t need = at + fn->nlocals + fn->maxstack;",
        "if (need > vm->stack_cap) vm_grow_stack(vm, need);",
        "Value *slot = vm->stack + at;",
        "for (uint32_t i = (uint32_t)b; i < fn->nlocals; i++) slot[i] = mk_unit();",
        "ENTER(slot, fn);"],
     inst ("SWITCH", [("n", Count)], (Fixed 1, 0), Switch,
           "Pop a constructor value; jump to the target of the JUMP of its tag among the n that follow, or past them.")
       ["/* the JUMPs are a table, which the loader has checked; each is",
        "   5 bytes, its target after its opcode */",
        "Value v = POP();",
        "int64_t tag = 0;",
        "if (val_is(v, T_CON0)) tag = val_imm(v);",
        "else if (val_is(v, T_PTR) && obj_kind(val_ptr(v)) == K_CON) tag = obj_contag(val_ptr(v));",
        "else FATAL(\"SWITCH on non-constructor\");",
        "if (tag >= 0 && tag < a) JUMP_TO(read_i32(code + PC + 5 * (uint32_t)tag + 1));",
        "else JUMP_TO(PC + 5 * (uint32_t)a);"],
     inst ("TAILCALLK", [("f", Function), ("n", Count)], (OperandValue 1, 0), TailCall,
           "Like CALLK, but the current frame is replaced.")
       ["POLL();",
        "Function *fn = &p->funcs[a];",
        "size_t at = FRAME->base;",
        "size_t from = (size_t)(sp - vm->stack) - (size_t)b;",
        "FRAME->func = (uint32_t)a;",
        "FRAME->closure = NULL;",
        "size_t need = at + fn->nlocals + fn->maxstack;",
        "if (need > vm->stack_cap) vm_grow_stack(vm, need);",
        "Value *slot = vm->stack + at;",
        "memmove(slot, vm->stack + from, (size_t)b * sizeof(Value));",
        "for (uint32_t i = (uint32_t)b; i < fn->nlocals; i++) slot[i] = mk_unit();",
        "ENTER(slot, fn);"],
     sharedBody
       (inst ("CONN", [("t", Tag), ("n", Count)], (OperandValue 1, 1), Next,
              "Pop n values (first pushed is field 0) and push constructor t made of them: one object of n fields, for a constructor whose argument is a tuple of n (middle-end M11).")
          ["if ((size_t)b > vm->sp) vm_fatal(vm, \"stack underflow\");",
           "Obj *c = vm_alloc_fields(vm, K_CON, (uint16_t)a, (uint32_t)b);",
           "Value *f = obj_fields(c);",
           "for (int32_t i = 0; i < b; i++) f[i] = vm->stack[vm->sp - (size_t)b + (size_t)i];",
           "vm->sp -= (size_t)b;",
           "vm_push(vm, mk_ptr(c));"]),
     inst ("FIELD", [("t", Tag), ("i", Field)], (Fixed 1, 1), Next,
           "Pop a constructor value that CONN made, of tag t, and push its field i; runevm-stack --checked stops where the tag is another.")
       ["Value v = POP();",
        "Obj *c = EXPECT(v, K_CON, \"constructor with fields\");",
        "/* the tag is not tested but --checked, as DECON's (decision D14) */",
        "if (p->checked && obj_contag(c) != a) FATAL(\"FIELD of a constructor of tag %d where %d is wanted\", (int)obj_contag(c), (int)a);",
        "if ((uint32_t)b >= obj_len(c)) FATAL(\"constructor field %d out of range\", b);",
        "PUSH(obj_field(c, b));"],
     (* Suspensions (docs/ir.md, Suspensions; docs/plans/language/haskell98.md,
        D11, D14), as in the register set: thunk_force is FORCE, then on its
        slow path UNIT and ENTER; a suspension's code says BLACKHOLE once it
        has read what it captured, and UPDATE with its value before it
        returns it. FORCE gives a selector whose tuple is evaluated (D17's C)
        its field first, as the collector would (vm_selected,
        runtime/heap.c), so that a program counts the same wherever its
        collections fall (D17's count). *)
     inst ("FORCE", [("o", Label)], (Fixed 1, 1), Branch,
           "Where the top of stack is no unevaluated suspension, replace it by its value -- what an indirection holds, else itself -- and jump to o; else leave it for the ENTER after.")
       ["Value v = TOP(0);",
        "if (val_is_ptr(v)) {",
        "  int k = obj_kind(val_ptr(v));",
        "  if (k == K_THUNK && obj_contag(val_ptr(v)) >= THUNK_SELECTOR) {",
        "      /* a selector whose tuple is evaluated: its field, as the",
        "         collector would give it (vm_selected, D17's count) */",
        "      Value w = vm_selected(vm, v);",
        "      if (w != v) {",
        "          TOP(0) = v = w;",
        "          k = val_is_ptr(v) ? obj_kind(val_ptr(v)) : -1;",
        "      }",
        "  }",
        "  if (k == K_THUNK) NEXT;",
        "  if (k == K_IND) TOP(0) = obj_field(val_ptr(v), 0);",
        "}",
        "JUMP_TO(a);"],
     inst ("ENTER", [], (Fixed 2, 1), Call,
           "Pop argument, pop a suspension, and enter it as CALL enters a closure; one under evaluation is a loop: the exception Loop is raised.")
       (["POLL();",
         "Value arg = POP();",
         "Value tv = POP();",
         "Obj *c = EXPECT(tv, K_THUNK, \"suspension\");",
         "/* a loop (D12): Loop raised, from here, as RAISE raises */",
         "if (obj_contag(c) == THUNK_BLACKHOLE) { SYNC(); vm_raise_loop(vm); RELOAD(); NEXT; }",
         "int64_t fidx = val_imm(obj_field(c, 0));",
         "if (fidx < 0 || (uint64_t)fidx >= p->nfuncs) FATAL(\"bad function index\");",
         "Function *fn = &p->funcs[fidx];",
         "size_t at = (size_t)(sp - vm->stack);",
         "vm_push_frame(vm, (uint32_t)fidx, c, PC, at);"]
        @ enter),
     sharedBody
       (inst ("BLACKHOLE", [], (Fixed 0, 0), Next,
              "The suspension running goes under evaluation: its code has read what it captured, which the collector no longer follows.")
          ["Obj *c = vm->frames[vm->fp].closure;",
           "if (!c || obj_kind(c) != K_THUNK) vm_fatal(vm, \"BLACKHOLE outside a suspension\");",
           "vm_blackhole(vm, c);"]),
     sharedBody
       (inst ("UPDATE", [], (Fixed 1, 0), Next,
              "Pop a value; the suspension running becomes an indirection to it; one that is an indirection already, lazy ML's that a force from inside it updated first, holds it now.")
          ["Value v = vm_pop(vm);",
           "Obj *c = vm->frames[vm->fp].closure;",
           "if (!c || (obj_kind(c) != K_THUNK && obj_kind(c) != K_IND)) vm_fatal(vm, \"UPDATE outside a suspension\");",
           "vm_update(vm, c, v);"]),
     (* Eval/apply proper (the haskell98 roadmap's D15 C, as the register
        set's CLOSUREN, CALLN and TAILCALLN): a closure's parameters in its
        contag (0 for one), a call of m - 1 arguments that tests them, and
        what does not match -- a partial application (a K_CLOSURE whose field
        0 is -1), a closure of other than m - 1 parameters -- the general
        path's in C (stack_apply). *)
     sharedBody
       (inst ("ARITY", [("k", Count)], (Fixed 1, 1), Next,
              "The closure on top, just made by CLOSURE, takes k parameters, k from 2: k in its contag, which a call of more than one argument tests, and in field 0 not its function f but -2 - f (CLOSURE_NARY), which a call of one finds negative.")
          ["Obj *c = vm_expect_obj(vm, *vm_top(vm, 0), K_CLOSURE, \"closure\");",
           "if (a < 2 || a > 65535) vm_fatal(vm, \"ARITY of %d parameters\", a);",
           "int64_t f = val_imm(obj_field(c, 0));",
           "if (f < 0) vm_fatal(vm, \"ARITY of a closure of no function\");",
           "c->contag = (uint16_t)a;",
           "obj_fill_field(c, 0, mk_int(CLOSURE_NARY(f)));   /* an immediate into a fresh closure: no barrier */"]),
     inst ("CALLN", [("m", Count)], (OperandValue 0, 1), Call,
           "Call the closure m - 1 below the top with the m - 1 values above it, m from 3, which become its locals 0 to m - 2; a closure of another number of parameters, or a partial application, is the general path's.")
       ["POLL();",
        "int32_t n = a - 1;   /* TOP takes a signed index */",
        "Value cv = TOP(n);",
        "Obj *c = EXPECT(cv, K_CLOSURE, \"closure in call\");",
        "int64_t w = val_imm(obj_field(c, 0));",
        "if (obj_contag(c) != n || w > CLOSURE_NARY(0)) APPLY(n, 0);",
        "int64_t fidx = CLOSURE_NARY(w);",
        "if ((uint64_t)fidx >= p->nfuncs) FATAL(\"bad function index\");",
        "Function *fn = &p->funcs[fidx];",
        "size_t at = (size_t)(sp - vm->stack) - (size_t)n - 1;",
        "vm_push_frame(vm, (uint32_t)fidx, c, PC, at);",
        "size_t need = at + fn->nlocals + fn->maxstack;",
        "if (need > vm->stack_cap) vm_grow_stack(vm, need);",
        "Value *slot = vm->stack + at;",
        "memmove(slot, slot + 1, (size_t)n * sizeof(Value));",
        "for (uint32_t i = (uint32_t)n; i < fn->nlocals; i++) slot[i] = mk_unit();",
        "ENTER(slot, fn);"],
     inst ("TAILCALLN", [("m", Count)], (OperandValue 0, 0), TailCall,
           "Like CALLN but the current frame is replaced.")
       ["POLL();",
        "int32_t n = a - 1;   /* TOP takes a signed index */",
        "Value cv = TOP(n);",
        "Obj *c = EXPECT(cv, K_CLOSURE, \"closure in call\");",
        "int64_t w = val_imm(obj_field(c, 0));",
        "if (obj_contag(c) != n || w > CLOSURE_NARY(0)) APPLY(n, 1);",
        "int64_t fidx = CLOSURE_NARY(w);",
        "if ((uint64_t)fidx >= p->nfuncs) FATAL(\"bad function index\");",
        "Function *fn = &p->funcs[fidx];",
        "size_t at = FRAME->base;",
        "FRAME->func = (uint32_t)fidx;",
        "FRAME->closure = c;",
        "size_t need = at + fn->nlocals + fn->maxstack;",
        "Value *from = sp - n;",
        "if (need > vm->stack_cap) { size_t k = (size_t)(from - vm->stack); vm_grow_stack(vm, need); from = vm->stack + k; }",
        "Value *slot = vm->stack + at;",
        "memmove(slot, from, (size_t)n * sizeof(Value));",
        "for (uint32_t i = (uint32_t)n; i < fn->nlocals; i++) slot[i] = mk_unit();",
        "ENTER(slot, fn);"],
     (* A switch on an int or a char (big-adts M9): a dense run of a match's
        constants, from the constant b, through the table of n JUMPs after
        it; a value below b, or n or more above it, goes past them. *)
     inst ("SWITCHINT", [("n", Count), ("b", Immediate)], (Fixed 1, 0), Switch,
           "Pop an int or a char; where it less b is below n, jump to the target of that JUMP among the n that follow, or past them.")
       ["/* the JUMPs are a table, which the loader has checked; each is",
        "   5 bytes, its target after its opcode; a value below b is far",
        "   above n, unsigned */",
        "Value v = POP();",
        "if (!val_is(v, T_INT)) FATAL(\"SWITCHINT on non-int\");",
        "uint64_t i = (uint64_t)val_int(v) - (uint64_t)(int64_t)b;",
        "if (i < (uint64_t)(uint32_t)a) JUMP_TO(read_i32(code + PC + 5 * (uint32_t)i + 1));",
        "else JUMP_TO(PC + 5 * (uint32_t)a);"],
     (* A switch on a word (big-adts F3): a dense run of a match's word
        constants, from the constant b, through the table of n JUMPs after
        it; a word below b, or n or more above it, unsigned, goes past
        them. *)
     inst ("SWITCHWORD", [("n", Count), ("b", Immediate)], (Fixed 1, 0), Switch,
           "Pop a word; where it less b, unsigned, is below n, jump to the target of that JUMP among the n that follow, or past them.")
       ["/* the JUMPs are a table, which the loader has checked; each is",
        "   5 bytes, its target after its opcode; a word below b is far",
        "   above n */",
        "Value v = POP();",
        "if (!val_is(v, T_WORD)) FATAL(\"SWITCHWORD on non-word\");",
        "uint64_t i = val_word(v) - (uint64_t)(int64_t)b;",
        "if (i < (uint64_t)(uint32_t)a) JUMP_TO(read_i32(code + PC + 5 * (uint32_t)i + 1));",
        "else JUMP_TO(PC + 5 * (uint32_t)a);"]]

  (* The same by opcode number. *)
  val info : instruction vector = Vector.fromList instructions
end
