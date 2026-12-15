-- Report 2010 2.4: "Variables and constructors have infix forms, the other four do not": no infix type constructor in
-- a type. Haskell 2010's copy of tests/hs/errors/lex.names.infix, which tests/hs2010/unshared.tsv keeps 98's: 2010
-- refuses `a :+: b` at the same place with D11's message, an operator in a type that TypeOperators allows (the
-- haskell2010 roadmap's M19g), where 98 leaves it, its module's body ending there.
module Main (main) where

f :: a :+: b -> a
f = undefined

main :: IO ()
main = return ()
