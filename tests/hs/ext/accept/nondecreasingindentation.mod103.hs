-- NondecreasingIndentation: GHC's testsuite, module/mod103 (E8's corpus,
-- extcorpus.tsv's row of NondecreasingIndentation): the `do` of a lambda
-- at the end of a `do` block's statement opens at that block's column.
-- GHC 9.4.7 accepts it.
module Foo where

g :: Int -> (Int -> IO a) -> IO a
g x cont = cont x

f :: Int -> IO Int
f x = do 
  g x $ \ y -> do
  f y


