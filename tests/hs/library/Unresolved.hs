-- hs/library/unresolved (the haskell2010 roadmap's M12c): a program over List, whose module imports Maybe, checked and
-- compiled against a copy of the library that does not compile, which rhc refuses, naming the library and the module.
module Main (main) where

import List (sort)

main :: IO ()
main = print (sort [3, 1, 2 :: Int])
