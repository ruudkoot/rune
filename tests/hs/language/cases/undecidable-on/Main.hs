{-# LANGUAGE Haskell2010, FlexibleContexts, UndecidableInstances #-}
-- an instance past the Paterson conditions
module Main (main) where

class Pretty a where
  pretty :: a -> String

instance Show a => Pretty (Maybe a) where
  pretty = maybe "none" show

-- the context is no smaller than the head
instance Pretty (Maybe a) => Pretty [a] where
  pretty xs = unwords (map (pretty . Just) xs)

main :: IO ()
main = do
  putStrLn (pretty [1, 2, 3 :: Int])
  putStrLn (pretty (Nothing :: Maybe Bool))
