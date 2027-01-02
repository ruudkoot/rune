(* The functions that the register VM makes of a program as it loads it,
   where the program has them not (vm_isa_after_load,
   runtime/register/isa_regs.c), as Low: with them in a program that has
   native code, they are native code as its others are, and the VM, which
   finds each by its name, makes none.

   * <fiber start>, which every fiber begins in, of a program that spawns:
     it calls the fiber's closure, its first parameter, with unit, its
     second, and ends the fiber.
   * <apply K R>, of a program that calls a closure with more than one
     argument or makes one of more than one parameter: a closure of K
     parameters, its first, applied to the K after it, and what that
     returns to the R after those (docs/bytecode.md, CALLN). One for each K
     up to the most parameters a closure of the program has, and each R up
     to one less than the most arguments a call of it passes, which is how
     many a partial application may be given past those it wants.
   * <apply return>, which returns its argument: what a tail call that
     makes a partial application is, of the same programs.

   Their code is the VM's, an instruction for an instruction, and they have
   no place in the source, as the VM's have none. A unit that is loaded
   while the program runs may need more of them, which the VM makes. *)
structure VmFuncs =
struct
  structure L = Low

  (* What the VM counts of a program (Program.apply_amax, apply_nmax and
     spawns, vm.h), 0 where it has none: the most parameters of a closure
     of more than one, and the most arguments of a call through a closure
     of more than one *)
  fun counts (p : L.program) : {parameters : int, arguments : int, spawns : bool} =
    let
      val arity = List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, List.length (#params f))) IntMap.empty p
      fun operation (oper, acc as {parameters, arguments, spawns}) =
        case oper of
          L.Closure (f, _) =>
            (case IntMap.find (arity, f) of
               SOME k => if k >= 2 andalso k > parameters then {parameters = k, arguments = arguments, spawns = spawns} else acc
             | NONE => acc)
        | L.CallN (_, xs) => {parameters = parameters, arguments = Int.max (arguments, List.length xs), spawns = spawns}
        | L.Prim ("fiber_spawn", _) => {parameters = parameters, arguments = arguments, spawns = true}
        | _ => acc
      fun block ({instrs, transfer, ...} : L.block, acc) =
        let val acc = List.foldl (fn (L.Def (_, oper), acc) => operation (oper, acc) | (_, acc) => acc) acc instrs
        in case transfer of L.TailCallN (f, xs) => operation (L.CallN (f, xs), acc) | _ => acc end
    in
      List.foldl (fn (f : L.func, acc) => List.foldl block acc (#blocks f)) {parameters = 0, arguments = 0, spawns = false} p
    end

  (* a function of one block and no captures: nparams parameters, then the
     variables it defines, each of the representation given *)
  fun function (id, name, nparams, instrs, transfer, defined : L.rep list, result) : L.func =
    {id = id, name = name, params = List.tabulate (nparams, fn i => i), ncaptured = 0, nvars = nparams + List.length defined,
     blocks = [{label = 0, params = [], instrs = instrs, transfer = transfer}], pos = NONE,
     reps = Vector.fromList (List.tabulate (nparams, fn _ => L.RAny) @ defined), result = result, captures = []}

  fun fiberStart id =
    function (id, "<fiber start>", 2, [L.Def (2, L.Call (0, 1)), L.Def (3, L.Prim ("fiber_end", [2]))], L.Return 3,
              [L.RAny, L.RUnit], L.RUnit)
  fun applyReturn id = function (id, "<apply return>", 1, [], L.Return 0, [], L.RAny)
  (* (a call of one argument is no call of several) *)
  fun apply (k, r) id =
    let
      val given = List.tabulate (k, fn i => 1 + i) and rest = List.tabulate (r, fn i => k + 1 + i)
      val returned = k + r + 1
    in
      function (id, "<apply " ^ Int.toString k ^ " " ^ Int.toString r ^ ">", returned,
                [L.Def (returned, case given of [x] => L.Call (0, x) | _ => L.CallN (0, given))],
                case rest of [x] => L.TailCall (returned, x) | _ => L.TailCallN (returned, rest), [L.RAny], L.RAny)
    end

  (* Those that the program needs, in the order in which the VM makes them,
     numbered from the first number that it has not *)
  fun program (p : L.program) : L.program =
    let
      val {parameters, arguments, spawns} = counts p
      val applies =
        if parameters = 0 andalso arguments = 0 then []
        else
          applyReturn
          :: List.concat (List.tabulate (Int.max (parameters, 1), fn k =>
                            List.tabulate (Int.max (arguments, 1) - 1, fn r => apply (k + 1, r + 1))))
      val first = 1 + List.foldl (fn (f : L.func, m) => Int.max (#id f, m)) ~1 p
    in
      List.rev (#2 (List.foldl (fn (make, (id, fs)) => (id + 1, make id :: fs)) (first, [])
                               ((if spawns then [fiberStart] else []) @ applies)))
    end
end
