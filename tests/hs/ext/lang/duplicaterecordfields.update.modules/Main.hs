-- DuplicateRecordFields: an update's field of two imported types is the
-- field of the one type that has a field of each name the update gives:
-- `name` and `age` are A's P's, `name` alone is B's Q's too. GHC 9.4.7
-- prints the same.
module Main (main) where

import A
import B

older :: P -> P
older p = p {name = "Bob", age = 40}

main :: IO ()
main = print (older (P "Alice" 30), Q "Rex")
