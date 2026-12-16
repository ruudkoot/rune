{-# LANGUAGE Haskell2010, RecordWildCards, DuplicateRecordFields, NoFieldSelectors #-}
-- The record names on by the header of a module of Haskell 2010: two
-- types' `name`, a function `size` beside the field `size`, and `..`.
module Main (main) where

data Item = Item { name :: String, size :: Int } deriving Show
data Shelf = Shelf { name :: String, items :: [Item] } deriving Show

size :: Shelf -> Int
size Shelf {..} = sum [s | Item {size = s} <- items]

label :: Item -> String
label Item {..} = name ++ "/" ++ show size

main :: IO ()
main = do
  let name = "pen"
      size = 2
      shelf = Shelf {name = "desk", items = [Item {..}, Item {name = "cup", size = 3}]}
  print (size' shelf, map label (itemsOf shelf))
  where
    size' = size
    itemsOf Shelf {items = is} = is
