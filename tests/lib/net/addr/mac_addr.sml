(* libraries: test/unit *)
(* MacAddr: the three texts, the bytes, the individual/group and
   universal/local bits, and the order. *)
structure MacAddrTest =
struct
  val check = Expect.that

  fun mac s = case MacAddr.fromString s of SOME m => m | NONE => Expect.fail ("not an address: " ^ s)
  fun same (label, got, expected) = check (label ^ ": expected " ^ expected ^ ", got " ^ got, got = expected)
  fun read s = case MacAddr.fromString s of SOME m => MacAddr.toString m | NONE => "NONE"

  fun texts () =
    (List.app (fn (s, out) => same ("fromString " ^ s, read s, out))
       [("00:1a:2b:3c:4d:5e", "00:1a:2b:3c:4d:5e"), ("00:1A:2B:3C:4D:5E", "00:1a:2b:3c:4d:5e"),
        ("00-1A-2B-3C-4D-5E", "00:1a:2b:3c:4d:5e"), ("001a.2b3c.4d5e", "00:1a:2b:3c:4d:5e"),
        ("001A.2B3C.4D5E", "00:1a:2b:3c:4d:5e"), ("ff:ff:ff:ff:ff:ff", "ff:ff:ff:ff:ff:ff"),
        ("00:00:00:00:00:00", "00:00:00:00:00:00"),
        ("0:1a:2b:3c:4d:5e", "NONE"), ("000:1a:2b:3c:4d:5e", "NONE"), ("00:1a:2b:3c:4d", "NONE"),
        ("00:1a:2b:3c:4d:5e:6f", "NONE"), ("00:1a-2b:3c:4d:5e", "NONE"), ("00:1a:2b:3c:4d:5g", "NONE"),
        ("001a2b3c4d5e", "NONE"), ("001a.2b3c", "NONE"), ("001a.2b3c.4d5e.6f70", "NONE"), ("01a.2b3c.4d5e", "NONE"),
        ("001a:2b3c:4d5e", "NONE"), ("00.1a.2b.3c.4d.5e", "NONE"), ("", "NONE"), (" 00:1a:2b:3c:4d:5e", "NONE"),
        ("00:1a:2b:3c:4d:5e ", "NONE"), ("+0:1a:2b:3c:4d:5e", "NONE"), ("00::1a:2b:3c:4d", "NONE"),
        ("00-1a:2b-3c-4d-5e", "NONE"), ("001a.2b3c-4d5e", "NONE"), ("aA:bB:cC:dD:eE:fF", "aa:bb:cc:dd:ee:ff")];
     check ("oversized inputs rejected",
            MacAddr.fromString (CharVector.tabulate (20000, fn i => if i mod 3 = 2 then #":" else #"a")) = NONE
            andalso MacAddr.fromString (CharVector.tabulate (20000, fn _ => #".")) = NONE);
     check ("the forms are one address", MacAddr.fromString "00-1A-2B-3C-4D-5E" = MacAddr.fromString "001a.2b3c.4d5e"))

  fun bytes () =
    (check ("toBytes", MacAddr.toBytes (mac "00:1a:2b:3c:4d:5e") = Word8Vector.fromList [0wx00, 0wx1a, 0wx2b, 0wx3c, 0wx4d, 0wx5e]);
     check ("fromBytes", MacAddr.fromBytes (Word8Vector.fromList [0wx00, 0wx1a, 0wx2b, 0wx3c, 0wx4d, 0wx5e])
                         = SOME (mac "00:1a:2b:3c:4d:5e"));
     check ("fromBytes of other lengths",
            List.all (fn n => MacAddr.fromBytes (Word8Vector.tabulate (n, fn _ => 0w0)) = NONE) [0, 5, 7, 8, 16]);
     check ("broadcast", MacAddr.toString MacAddr.broadcast = "ff:ff:ff:ff:ff:ff"))

  fun bits () =
    (check ("multicast", MacAddr.isMulticast (mac "01:00:5e:00:00:fb") andalso MacAddr.isMulticast (mac "33:33:00:00:00:01")
                         andalso MacAddr.isMulticast MacAddr.broadcast andalso not (MacAddr.isMulticast (mac "00:1a:2b:3c:4d:5e"))
                         andalso not (MacAddr.isMulticast (mac "fe:ff:ff:ff:ff:ff")));
     check ("local", MacAddr.isLocal (mac "02:00:00:00:00:01") andalso MacAddr.isLocal (mac "33:33:00:00:00:01")
                     andalso not (MacAddr.isLocal (mac "00:1a:2b:3c:4d:5e")) andalso not (MacAddr.isLocal (mac "fd:00:00:00:00:00"))))

  fun order () =
    check ("compare", MacAddr.compare (mac "00:00:00:00:00:01", mac "00:00:00:00:01:00") = LESS
                      andalso MacAddr.compare (mac "01:00:00:00:00:00", mac "00:ff:ff:ff:ff:ff") = GREATER
                      andalso MacAddr.compare (mac "00:1a:2b:3c:4d:5e", mac "00-1A-2B-3C-4D-5E") = EQUAL)

  val tests =
    Test.describe "mac_addr"
      [Test.it "text" texts, Test.it "bytes" bytes, Test.it "bits" bits, Test.it "order" order]
end

structure MacAddrMain = Main (struct val name = "net/addr/mac_addr" val tests = MacAddrTest.tests end)
val () = MacAddrMain.main ()
