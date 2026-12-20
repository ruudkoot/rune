(* libraries: test/unit json *)
(* Regression tests for Serve's JSON parser & JsonEmit serializer (B25). *)
structure ServeJsonTest =
struct
  val check = Expect.that

  fun runServe (runeBin : string, requests : string list) : Json.value list =
    let
      val toServe = Posix.IO.pipe ()
      val fromServe = Posix.IO.pipe ()
      val () = Posix.IO.setfd (#outfd toServe, Posix.IO.FD.cloexec)
      val () = Posix.IO.setfd (#infd fromServe, Posix.IO.FD.cloexec)
      val errf =
        Posix.FileSys.openf
          ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])
      fun fdNum fd = SysWord.toInt (Posix.FileSys.fdToWord fd)
      val (prog, baseArgs) =
        if String.isSuffix ".rbc" runeBin then ("bin/runevm", ["bin/runevm", runeBin, "--lib", "lib"])
        else (runeBin, [runeBin])
      val pid =
        Subprocess.spawn
          {program = prog,
           args = baseArgs @ ["--serve", "--no-cache"],
           env = NONE,
           search = false,
           dir = NONE,
           stdin = SOME (fdNum (#infd toServe)),
           stdout = SOME (fdNum (#outfd fromServe)),
           stderr = SOME (fdNum errf),
           group = false,
           limits = Subprocess.unlimited}
      val () = (Posix.IO.close (#infd toServe); Posix.IO.close (#outfd fromServe); Posix.IO.close errf)
      fun writeAll s =
        let
          val bytes = Byte.stringToBytes (s ^ "\n")
          fun go sl =
            if Word8VectorSlice.length sl = 0 then ()
            else
              let val k = Posix.IO.writeVec (#outfd toServe, sl)
              in go (Word8VectorSlice.subslice (sl, k, NONE)) end
        in go (Word8VectorSlice.full bytes) end
      val pending = ref ""
      fun readLine () =
        case CharVector.findi (fn (_, c) => c = #"\n") (!pending) of
          SOME (i, _) =>
            let val line = String.substring (!pending, 0, i)
            in pending := String.extract (!pending, i + 1, NONE); SOME line end
        | NONE =>
            let val v = Posix.IO.readVec (#infd fromServe, 65536)
            in
              if Word8Vector.length v = 0 then NONE
              else (pending := !pending ^ Byte.bytesToString v; readLine ())
            end
      fun sendAndRecv req =
        (writeAll req;
         case readLine () of
           SOME line => Json.decode line
         | NONE => raise Fail ("serve exited before replying to: " ^ req))
      val answers = List.map sendAndRecv requests
      val _ = sendAndRecv "{\"jsonrpc\":\"2.0\",\"id\":999,\"method\":\"shutdown\",\"params\":{}}"
      val () = Posix.IO.close (#outfd toServe)
      val () = Posix.IO.close (#infd fromServe)
      val _ = Subprocess.wait (SOME pid)
    in
      answers
    end

  fun errorCode (v : Json.value) : IntInf.int option =
    case Json.member ("error", v) of
      SOME err =>
        (case Json.member ("code", err) of
           SOME n => Json.toIntInf n
         | NONE => NONE)
    | NONE => NONE

  fun isParseError (v : Json.value) : bool =
    errorCode v = SOME (IntInf.fromInt ~32700)

  fun hasResult (v : Json.value) : bool =
    isSome (Json.member ("result", v))

  fun run () =
    let
      val runeBin =
        case CommandLine.arguments () of
          p :: _ => p
        | [] => "bin/rune"
      val badRequests =
        [ (* B25-1: unverified true/false/null tokens *)
          "{\"jsonrpc\":\"2.0\",\"id\":truex,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":falsex,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":nullx,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":tr,\"method\":\"initialize\",\"params\":{}}",
          (* B25-2: missing, leading, trailing, double commas *)
          "{\"jsonrpc\":\"2.0\" \"id\":1,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{},}",
          "{,\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":[1 2],\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":[1,],\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":[,1],\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":[1,,2],\"method\":\"initialize\",\"params\":{}}",
          (* B25-3: bad \\u escapes, lone surrogates, trailing backslash, trailing junk *)
          "{\"jsonrpc\":\"2.0\",\"id\":\"\\u12zz\",\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":\"\\ud800\",\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":\"abc\\",
          "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{}} extra"
        ]
      val badAnswers = runServe (runeBin, badRequests)
      val () =
        ListPair.app
          (fn (req, ans) => check ("rejects malformed JSON: " ^ req, isParseError ans))
          (badRequests, badAnswers)
      val minIntStr =
        case Int.minInt of
          SOME m => "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt m))
        | NONE => "-4611686018427387904"
      val goodRequests =
        [ "{\"jsonrpc\":\"2.0\",\"id\":true,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":false,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":null,\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":\"a\\u0000b\",\"method\":\"initialize\",\"params\":{}}",
          "{\"jsonrpc\":\"2.0\",\"id\":" ^ minIntStr ^ ",\"method\":\"hover\",\"params\":{\"files\":[],\"path\":\"a.sml\",\"text\":\"\",\"offset\":" ^ minIntStr ^ "}}"
        ]
      val goodAnswers = runServe (runeBin, goodRequests)
    in
      case goodAnswers of
        [aTrue, aFalse, aNull, aNul, aMinInt] =>
          (check ("accepts true id", hasResult aTrue andalso Json.member ("id", aTrue) = SOME (Json.Bool true));
           check ("accepts false id", hasResult aFalse andalso Json.member ("id", aFalse) = SOME (Json.Bool false));
           check ("accepts null id", hasResult aNull andalso Json.member ("id", aNull) = SOME Json.Null);
           check ("roundtrips \\u0000 via JsonEmit",
             hasResult aNul andalso Json.member ("id", aNul) = SOME (Json.String "a\000b"));
           check ("handles Int.minInt without Overflow",
             hasResult aMinInt andalso Json.member ("result", aMinInt) = SOME Json.Null))
      | _ => check ("received expected count of good answers", false)
    end
end

structure ServeJsonTestMain = Main (struct
  val name = "driver-serve-json"
  val tests = Test.describe "driver-serve-json" [Test.it "b25-json-parser" ServeJsonTest.run]
end)

val () = ServeJsonTestMain.main ()
