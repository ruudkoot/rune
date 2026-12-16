-- NoFieldSelectors: a field is no function, its selector gone, and is a
-- field in a record's construction, pattern and update alone; a value of
-- its name, the module's own (`size`) or the Prelude's (`not`), is that
-- value, and with DisambiguateRecordFields the record's fields are the
-- type's, as each record's constructor or the update tells them. GHC
-- 9.4.7 prints the same.
module Main (main) where

data Box = Box { size :: Int, not :: Bool } deriving Show

size :: [a] -> Int
size = length

grow :: Box -> Box
grow b@Box {size = s} = b {size = s + 1, not = True}

main :: IO ()
main = do
  let b = Box {size = 2, not = False}
  print (size "abc", not True, b, grow b)
  case grow b of
    Box {size = n} -> print n
