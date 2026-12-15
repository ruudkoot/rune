-- TypeOperators with StarIsType on (both editions' own rule): `*` is the
-- kind of types, so no type operator, and a declaration of it is refused.
-- GHC 9.4.7 refuses it too.
module Main (main) where

data a * b = Times a b

main :: IO ()
main = return ()
