-- Without NoImplicitPrelude (noimplicitprelude in tests/hs/ext/lang has
-- it): the Prelude's implicit import puts its `map` in scope beside the
-- module's own, and a use of the name is ambiguous (5.5.2). GHC 9.4.7
-- refuses it so too, with System.IO for IO.
module Main (main) where

import IO (print)

map :: (a -> b) -> [a] -> [b]
map _ [] = []
map f (x : xs) = f x : map f xs

main :: IO ()
main = print (map not [True])
