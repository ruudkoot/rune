-- ExistentialQuantification: a constructor's context on its type's own parameter is a GADT's local given
-- (the haskell2010 roadmap's T4b), which rhc does not support (D37 (i)); GHC 9.4.7 accepts it.
module Main (main) where

data R a = Show a => MkR a

main :: IO ()
main = case MkR 'x' of MkR c -> print c
