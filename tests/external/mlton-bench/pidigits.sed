# the digits still to skip are counted from the argument, an IntInf.int, which
# only a use past the declaration says: the type an overloaded 0 and - take
# by then is int (docs/language.md, Overloading)
s/^         fun loop (ds, k, n) =$/         fun loop (ds, k, n : IntInf.int) =/
