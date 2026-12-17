{-# LANGUAGE Haskell2010, ExistentialQuantification #-}
-- ExistentialQuantification by a pragma in a module of 2010 (M25): a
-- constructor that hides a type, its context on it, and a signature
-- headed by `forall`, which the name's ExplicitForAll reads
module Main (main) where

data Showable = forall a. Show a => MkShowable a

showAll :: forall t. [t] -> (t -> Showable) -> [String]
showAll xs f = [show v | MkShowable v <- map f xs]

main :: IO ()
main = mapM_ putStrLn (showAll [1, 2, 3 :: Int] (\n -> if even n then MkShowable n else MkShowable (show n)))
