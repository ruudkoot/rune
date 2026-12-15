-- H's probe (M16b): a derived Ord and Ix of an enumeration compare the constructors' positions, which are Ints
-- whatever the module's `default` says; under `default ()` a literal there would have no type. An enumeration's
-- positions are its tags (D42); a type of fields compares two constructors by positions HsDerive writes, Ints too.
module NoDefault (check) where

import Ix (Ix, range, index)

default ()

data E = A | B | C deriving (Eq, Ord, Enum, Bounded, Show, Read, Ix)

data F = P Int | Q deriving (Eq, Ord)

check :: (Ordering, [E], [E], Int, Ordering)
check = (compare A B, [A ..], range (A, C), index (A, C) B, compare (P 1) Q)
