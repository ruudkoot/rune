-- NoImplicitPrelude (X1's noprelude.hs): a module that imports nothing has
-- no Prelude's name in scope, `IO` the first it names. GHC 9.4.7 refuses
-- it so too.
module Main where
main :: IO ()
main = print (1 + 1 :: Int)
