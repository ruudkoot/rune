(* The values of the top-level environment. Compiled before every program,
   so this file names no structure: everything is written on primitives, and
   List, String, Char, Real, Vector and Option take their members of the same
   name from here. *)

fun not true = false
  | not false = true

fun ignore _ = ()

fun (f o g) x = f (g x)

fun a before b = a

fun getOpt (SOME v, _) = v
  | getOpt (NONE, d) = d

fun isSome (SOME _) = true
  | isSome NONE = false

fun valOf (SOME v) = v
  | valOf NONE = raise Option

(* What a call of the system that fails raises, declared here since print
   does: `IO.Io` and `OS.SysErr` are these two (RuneError has what is made of
   a syserror, an errno). *)
structure RuneFailure :>
sig
  eqtype syserror
  val toInt : syserror -> int
  val fromInt : int -> syserror
  exception SysErr of string * syserror option
  exception Io of {name : string, function : string, cause : exn}
end =
struct
  type syserror = int
  fun toInt (e : syserror) = e
  fun fromInt (e : int) : syserror = e
  exception SysErr of string * syserror option
  exception Io of {name : string, function : string, cause : exn}
end

(* What print does: what TextIO.print does to a stdOut that is as the program
   found it, on the VM's file 1 (RuneFile), until TextIO is there and puts its
   own function here. *)
structure RunePrint =
struct
  local
    val write = _prim "file_write" : int * string -> bool
    val flush = _prim "file_flush" : int -> bool
    val wait = _prim "file_wait" : int -> bool
    val error = _prim "file_error" : unit -> string
    val errno = _prim "file_errno" : unit -> int
    (* one that said false has not failed where there is no error: the VM has
       the text, and the fiber waits until it has gone *)
    fun done (true, _) = ()
      | done (false, function) =
          if errno () = 0 andalso wait 1 then ()
          else raise RuneFailure.Io {name = "<stdOut>", function = function,
                                     cause = RuneFailure.SysErr (error (), SOME (RuneFailure.fromInt (errno ())))}
  in
    val print : (string -> unit) ref = ref (fn s => (done (write (1, s), "output"); done (flush 1, "flushOut")))
  end
end

(* `print s` writes `s` to the standard output.

   It is `TextIO.print`: `s` goes to `TextIO.stdOut`, which is flushed. So
   each call is a write of the system's, and slow. A program that prints much
   should use `TextIO.output (TextIO.stdOut, s)` and flush once: what it
   writes waits in the stream's block, which is written when it is full, at a
   flush and when the program ends. A buffered print is left for later.

   Implementation: `print/before-TextIO`. `TextIO` is loaded for the programs
   that name it. In one that does not, nothing can have replaced or closed
   `TextIO.stdOut`, and `print` does by itself what `TextIO.print` would. In
   one that does, `print` is `TextIO.print`, and what that needs is kept
   where nothing is printed too: a program that only reads a file by
   `TextIO` has 55,766 bytes of bytecode where it had 41,957. *)
fun print s = !RunePrint.print s

(* ---- lists ---- *)
fun null [] = true
  | null _ = false

fun hd (x :: _) = x
  | hd [] = raise Empty

fun tl (_ :: xs) = xs
  | tl [] = raise Empty

fun length l =
  let fun go ([], n) = n
        | go (_ :: xs, n) = go (xs, n + 1)
  in go (l, 0) end

fun rev l =
  let fun go ([], acc) = acc
        | go (x :: xs, acc) = go (xs, x :: acc)
  in go (l, []) end

fun [] @ ys = ys
  | (x :: xs) @ ys = x :: (xs @ ys)

fun app f [] = ()
  | app f (x :: xs) = (f x; app f xs)

fun map f [] = []
  | map f (x :: xs) = f x :: map f xs

fun foldl f init [] = init
  | foldl f init (x :: xs) = foldl f (f (x, init)) xs

fun foldr f init [] = init
  | foldr f init (x :: xs) = f (x, foldr f init xs)

(* ---- strings and characters ---- *)
(* `^`, `size`, `concat` and `substring` are the compiler's, overloaded over
   the class String as the comparisons are, `string` by default
   (lib/compiler/elab/env.sml; docs/language.md, Deviations, Overloading) *)
val str = _prim "string_from_char" : char -> string
val implode = _prim "string_implode" : char list -> string
val explode = _prim "string_explode" : string -> char list
val ord = _prim "char_ord" : char -> int
val chr = _prim "int_to_char" : int -> char

(* ---- reals and vectors ---- *)
val real = _prim "int_to_real" : int -> real
val floor = _prim "real_floor" : real -> int
val ceil = _prim "real_ceil" : real -> int
val round = _prim "real_round" : real -> int
val trunc = _prim "real_trunc" : real -> int
val vector = _prim "vector_from_list" : 'a list -> 'a vector

(* ---- exceptions ---- *)
val exnName = _prim "exn_name" : exn -> string

(* "will at least contain the string exnName ex" *)
fun exnMessage (Fail s) = "Fail: " ^ s
  | exnMessage e = exnName e
