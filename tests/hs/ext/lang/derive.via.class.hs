-- DerivingVia (the haskell2010 roadmap's M21b): an instance written once for a newtype of the program's own,
-- reused for a data type and for a newtype of the same representation, each dictionary the via type's cast whole
-- (D37); DerivingVia implies DerivingStrategies. GHC 9.4.7 prints the same.
module Main (main) where

class Pretty a where
  pretty :: a -> String

newtype Shown a = Shown a

instance Show a => Pretty (Shown a) where
  pretty (Shown a) = "<" ++ show a ++ ">"

data Colour = Red | Green
  deriving stock (Show)
  deriving (Pretty) via (Shown Colour)

newtype Metres = Metres Int deriving Pretty via (Shown Int)

newtype Pair a = Pair (a, a) deriving Pretty via (Shown (a, a))

main :: IO ()
main = do
  putStrLn (pretty Green)
  putStrLn (pretty (Metres 12))
  putStrLn (pretty (Pair ('a', 'b')))
