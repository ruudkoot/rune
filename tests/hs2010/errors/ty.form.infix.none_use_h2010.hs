-- Report 2010 4.1.2: no infix type constructor but (->): not x :: Int :+: Int. Haskell 2010's copy of
-- tests/hs/errors/ty.form.infix.none_use, which tests/hs2010/unshared.tsv keeps 98's: 2010 refuses `Int :+: Int` at
-- the same place with D11's message, an operator in a type that TypeOperators allows (the haskell2010 roadmap's M19g),
-- where 98 leaves it, its module's body ending there.
module Main (main) where

x :: Int :+: Int
x = undefined

main :: IO ()
main = return ()
