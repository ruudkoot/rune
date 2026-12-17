-- TypeOperators implies ExplicitNamespaces, which rhc does not support:
-- the setting stands, and `type` in an export list is refused where it is
-- written, naming both (the haskell2010 roadmap's C4). GHC 9.4.7 accepts
-- it, ExplicitNamespaces on by the implication (E5's P05b).
module Main (main, type (:+:)) where

data a :+: b = L a | R b

main :: IO ()
main = return ()
