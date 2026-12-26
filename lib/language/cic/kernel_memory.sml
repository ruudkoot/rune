(* Tables on `MemoTable`, and identities that fit a key two at a time.

   Implements: KERNEL_MEMORY *)
structure KernelMemory :> KERNEL_MEMORY =
struct
  type id = int
  type key = int
  type bounds = {most : int, kept : int, identities : int}
  type 'a table = 'a MemoTable.table

  (* 2^31 is written as a product, which the compiler works out, since an
     `int` may be too narrow to have it: it is then not reached. *)

  val standard = {most = 6000000, kept = 400000,
                  identities = case Int.precision of
                                 SOME p => if p < 63 then 1073741823 else 65536 * 32768
                               | NONE => 65536 * 32768}

  (* Identities below `stop` are given without a look at anything else, as many
     as `piece` at a time. *)
  datatype memory =
    Memory of {next : int ref, stop : int ref, given : int ref, after : int ref, kept : int,
               identities : int, group : MemoTable.group}

  val piece = 65536

  fun tooMany n = Verdict.exhausted ("there are more than " ^ Int.toString n ^ " values or terms")

  fun new ({most, kept, identities} : bounds) =
    if case Int.precision of SOME p => p < 63 | NONE => false
    then Verdict.exhausted "a key of two identities needs integers of 63 bits"
    else if most < 1 orelse kept < 0 orelse identities < 1 orelse identities > 65536 * 32768 then raise Domain
    else Memory {next = ref 0, stop = ref 0, given = ref 0, after = ref 0, kept = kept,
                 identities = identities, group = MemoTable.group most}

  fun more (Memory {next, stop, identities, ...}) =
    (CheckLimits.poll ();
     if !next >= identities then tooMany identities
     else stop := Int.min (identities, !next + piece))

  fun fresh (m as Memory {next, stop, ...}) =
    let val n = !next
    in
      if n >= !stop then (more m; fresh m)
      else (next := n + 1; n)
    end

  fun id n = if n < 0 orelse n >= 65536 * 32768 then tooMany (65536 * 32768) else n
  fun number i = i
  fun one i = i
  fun pair (i, j) = i * (65536 * 32768) + j

  fun table (Memory {group, ...}, none) = MemoTable.table (group, none)
  val find = MemoTable.find
  val add = MemoTable.add
  fun onEmpty (Memory {group, ...}, f) = MemoTable.onEmpty (group, f)

  fun empty (Memory {next, stop, given, after, group, ...}) =
    (MemoTable.empty group; given := !given + !next; next := 0; stop := 0; after := !after + 1)

  (* The identities begin again too when half of them are gone, whatever the
     tables hold. *)
  fun declared (m as Memory {next, kept, identities, group, ...}) =
    (if MemoTable.held group > kept orelse !next > identities div 2 then empty m else (); CheckLimits.poll ())

  type counts = {entries : int, within : int, after : int, identities : int}

  fun counts (Memory {next, given, after, group, ...}) =
    {entries = MemoTable.held group, within = MemoTable.emptied group, after = !after,
     identities = !given + !next}
end
