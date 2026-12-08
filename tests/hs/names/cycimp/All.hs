-- A cycle that imports from outside it: A and B export each other's module,
-- as in cyc, and both import C, under a Prelude of the program's own, empty,
-- so the library is not read. 5 pairs at the least fixpoint: C's c is in
-- scope in A and in B, but neither exports it, for each would export it only
-- because the other does. An iteration started above nothing, from what the
-- cycle's imports give it, keeps c, 7 pairs (hs/names/mutants).
module All () where

import A
import B
import C
