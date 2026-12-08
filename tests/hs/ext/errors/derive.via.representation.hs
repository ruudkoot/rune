-- DerivingVia: the via type must have the type's representation, and Shown Bool's is Bool's, not Int's; GHC 9.4.7
-- refuses it too ("Couldn't match representation of type 'Int' with that of 'Bool'").
module Main (main) where

class Pretty a where
  pretty :: a -> String

newtype Shown a = Shown a

instance Show a => Pretty (Shown a) where
  pretty (Shown a) = show a

newtype Metres = Metres Int deriving Pretty via (Shown Bool)

main :: IO ()
main = putStrLn (pretty (Metres 1))
