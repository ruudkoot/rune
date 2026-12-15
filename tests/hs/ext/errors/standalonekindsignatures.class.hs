-- StandaloneKindSignatures: a class's kind ends in Data.Kind's
-- `Constraint`, which rhc has no name for, so a kind signature of a class
-- is refused. GHC 9.4.7 refuses this one too, its kind ending in `*`.
module Main (main) where

type C :: * -> *
class C a

main :: IO ()
main = return ()
