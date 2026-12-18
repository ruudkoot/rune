{-# LANGUAGE Haskell2010, ExistentialQuantification, TypeApplications #-}
-- ExistentialQuantification with TypeApplications (M25): a type argument
-- to an existential constructor names its type's parameters and then the
-- types its `forall` hides, in the `forall`'s order as GHC's, not the
-- order its context or fields first name them; one no field has takes
-- one too, `@_` leaves one to inference; here and from another module
module Main (main) where

import Hidden

-- as Hidden's Box, declared here
data Pair = forall a b. (Show b, Show a) => Pair b a

openPair :: Pair -> String
openPair (Pair y x) = show x ++ " " ++ show y

main :: IO ()
main = do
  putStrLn (openPair (Pair @Int @Double 1 2))
  putStrLn (open (Box @Int @Double 1 2))
  putStrLn (open (Box @_ @Double 1 (2 :: Int)))
  putStrLn (openTagged (Tagged @Char @Int @Double 'x' 1 2))
  putStrLn (openPhantom (Phantom @Int @Bool True))
  putStrLn (concatMap open [Box @Integer @Integer 3 4, Box @Bool @Char 'y' False])
