-- StandaloneKindSignatures: the kind declared is the type's, so a use of
-- it at another kind is refused, here a parameter nothing uses, whose kind
-- would be inferred otherwise. GHC 9.4.7 refuses it too.
module Main (main) where

type Phantom :: * -> *
data Phantom f = Phantom

phantom :: Phantom Maybe
phantom = Phantom

main :: IO ()
main = return ()
