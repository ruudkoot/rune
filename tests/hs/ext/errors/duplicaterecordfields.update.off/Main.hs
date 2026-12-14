-- DisambiguateRecordFields without DuplicateRecordFields: an update's
-- field of two imported types is ambiguous, though one type alone has a
-- field of each name it gives, which DuplicateRecordFields would tell.
-- GHC 9.4.7 refuses it too.
module Main (main) where

import A
import B

older :: P -> P
older p = p {name = "Bob", age = 40}

main :: IO ()
main = print (older (P "Alice" 30), Q "Rex")
