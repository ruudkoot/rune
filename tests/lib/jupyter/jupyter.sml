(* libraries: test/unit json *)
(* Jupyter: the connection file, the signature of a message (against
   Python's hmac), messages written and read back, and what is refused.
   bin/rune-protocol-check interop jupyter drives a kernel with a client written from
   the messaging specification in Python. *)
structure JupyterTest =
struct
  val check = Expect.that

  val header = {msgId = "1", session = "s", username = "u", date = "d", msgType = "kernel_info_request", version = "5.4"}
  val m = {identities = ["peer"], header = header, parent = Json.Object [], metadata = Json.Object [],
           content = Json.Object [("code", Json.String "1 + 1;")], buffers = ["\000\001"]}

  fun raisesConnection f =
    (ignore (f ()); false) handle Jupyter.Connection _ => true

  fun connection () =
    let
      val c = Jupyter.readConnection
                "{\"shell_port\": 1, \"iopub_port\": 2, \"stdin_port\": 3, \"control_port\": 4, \"hb_port\": 5, \"ip\": \"127.0.0.1\", \"key\": \"k\", \"transport\": \"tcp\", \"signature_scheme\": \"hmac-sha256\", \"kernel_name\": \"rune\"}"
      val base = "\"shell_port\": 1, \"iopub_port\": 2, \"stdin_port\": 3, \"control_port\": 4, \"hb_port\": 5"
    in
      check ("the connection file", #shell c = 1 andalso #heartbeat c = 5 andalso #key c = "k" andalso #ip c = "127.0.0.1");
      check ("a connection file without ports", raisesConnection (fn () => Jupyter.readConnection "{}"));
      check ("non-object connection file rejected", raisesConnection (fn () => Jupyter.readConnection "[]"));
      check ("negative port rejected",
             raisesConnection (fn () => Jupyter.readConnection "{\"shell_port\": -1, \"iopub_port\": 2, \"stdin_port\": 3, \"control_port\": 4, \"hb_port\": 5}"));
      check ("port above 65535 rejected",
             raisesConnection (fn () => Jupyter.readConnection "{\"shell_port\": 65536, \"iopub_port\": 2, \"stdin_port\": 3, \"control_port\": 4, \"hb_port\": 5}"));
      check ("non-string key rejected (no silent auth bypass)",
             raisesConnection (fn () => Jupyter.readConnection ("{" ^ base ^ ", \"key\": 123}")));
      check ("null key rejected (no silent auth bypass)",
             raisesConnection (fn () => Jupyter.readConnection ("{" ^ base ^ ", \"key\": null}")));
      check ("non-string signature_scheme rejected",
             raisesConnection (fn () => Jupyter.readConnection ("{" ^ base ^ ", \"signature_scheme\": 256}")));
      check ("unsupported transport rejected",
             raisesConnection (fn () => Jupyter.readConnection ("{" ^ base ^ ", \"transport\": \"ipc\"}")))
    end

  fun signatures () =
    (check ("the signature, as Python's hmac makes it",
            Jupyter.sign ("secret", [Json.encode (Jupyter.headerJson header), "{}", "{}", "{}"])
            = "0d6348974bee3be88c2a4f57c3392d157b56caa910d0f4ffe2f39f52ebe64b11");
     check ("no key, no signature", Jupyter.sign ("", ["a"]) = ""))

  fun messages () =
    let
      val parts = Jupyter.encode "secret" m
      val emptySig = List.take (parts, 2) @ [""] @ List.drop (parts, 3)
      val shortSig = List.take (parts, 2) @ ["deadbeef"] @ List.drop (parts, 3)
      val nonHexSig = List.take (parts, 2) @ [CharVector.tabulate (64, fn _ => #"z")] @ List.drop (parts, 3)
      val truncated = List.take (parts, 6)
      val nonObjContent =
        let
          val h = Json.encode (Jupyter.headerJson header)
          val sigHex = Jupyter.sign ("secret", [h, "{}", "{}", "[]"])
        in ["peer", "<IDS|MSG>", sigHex, h, "{}", "{}", "[]"] end
      val nonObjParent =
        let
          val h = Json.encode (Jupyter.headerJson header)
          val sigHex = Jupyter.sign ("secret", [h, "123", "{}", "{}"])
        in ["peer", "<IDS|MSG>", sigHex, h, "123", "{}", "{}"] end
      val badHeaderField =
        let
          val h = "{\"msg_id\":\"1\",\"msg_type\":\"t\",\"session\":123}"
          val sigHex = Jupyter.sign ("secret", [h, "{}", "{}", "{}"])
        in ["peer", "<IDS|MSG>", sigHex, h, "{}", "{}", "{}"] end
      val tooManyParts = parts @ List.tabulate (1030, fn _ => "x")
      val delimInBuf = {identities = ["peer"], header = header, parent = Json.Object [],
                        metadata = Json.Object [], content = Json.Object [], buffers = ["<IDS|MSG>"]}
    in
      check ("the parts on the wire", List.nth (parts, 1) = "<IDS|MSG>" andalso hd parts = "peer" andalso List.last parts = "\000\001");
      check ("written and read back", Jupyter.decode "secret" parts = SOME m);
      check ("another key refused", Jupyter.decode "other" parts = NONE);
      check ("empty signature refused when key non-empty", Jupyter.decode "secret" emptySig = NONE);
      check ("wrong-length signature refused", Jupyter.decode "secret" shortSig = NONE);
      check ("non-hex signature refused", Jupyter.decode "secret" nonHexSig = NONE);
      check ("truncated frame list refused", Jupyter.decode "secret" truncated = NONE);
      check ("non-object content refused", Jupyter.decode "secret" nonObjContent = NONE);
      check ("non-object parent refused", Jupyter.decode "secret" nonObjParent = NONE);
      check ("wrong-type optional header field refused", Jupyter.decode "secret" badHeaderField = NONE);
      check ("excessive frame count refused", Jupyter.decode "secret" tooManyParts = NONE);
      check ("delimiter inside binary buffer preserved",
             Jupyter.decode "secret" (Jupyter.encode "secret" delimInBuf) = SOME delimInBuf);
      check ("a changed content refused",
             Jupyter.decode "secret" (List.take (parts, 6) @ ["{\"code\":\"2\"}"] @ List.drop (parts, 7)) = NONE);
      check ("no delimiter refused", Jupyter.decode "secret" (List.filter (fn p => p <> "<IDS|MSG>") parts) = NONE)
    end

  val tests =
    Test.describe "jupyter"
      [Test.it "connection" connection, Test.it "signature" signatures, Test.it "messages" messages]
end

structure JupyterMain = Main (struct val name = "jupyter" val tests = JupyterTest.tests end)
val () = JupyterMain.main ()
