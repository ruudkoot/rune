(* Item: Section 2.5 [minor]. "In Section 2.2 the Definition includes only
   space, tab, newline, and formfeed into the set of obligatory formatting
   characters ... some major platforms require use of the carriage return
   character in text files."
   Book: reject(lexical) -- a carriage return outside a comment or string is
   not a formatting character of Section 2.2.
   Fix:  prints:ok -- every formatting character with an escape (HaMLet:
   vertical tab and carriage return as well).
   Tests: this file, whose lines end in CR LF. *)
val x = 1
val () = print "ok\n"
