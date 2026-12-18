-- rows: lib.datalist.init lib.datalist.last lib.datalist.length lib.datalist.null lib.datalist.plusplus lib.datalist.tail lib.datalist.export.intercalate lib.datalist.export.permutations lib.datalist.export.subsequences lib.datalist.intercalate lib.datalist.map lib.datalist.permutations lib.datalist.reverse lib.datalist.subsequences lib.datalist.foldl lib.datalist.foldl1 lib.datalist.foldr lib.datalist.foldr1 lib.datalist.all lib.datalist.and lib.datalist.any lib.datalist.concat lib.datalist.concatmap lib.datalist.maximum lib.datalist.minimum lib.datalist.or lib.datalist.product lib.datalist.sum lib.datalist.scanl lib.datalist.scanl1 lib.datalist.scanr lib.datalist.scanr1 lib.datalist.cycle lib.datalist.iterate lib.datalist.repeat lib.datalist.replicate lib.datalist.break lib.datalist.drop lib.datalist.dropwhile lib.datalist.export.stripprefix lib.datalist.span lib.datalist.splitat lib.datalist.stripprefix lib.datalist.take lib.datalist.takewhile lib.datalist.export.isinfixof lib.datalist.isinfixof lib.datalist.elem lib.datalist.lookup lib.datalist.notelem lib.datalist.filter lib.datalist.bangbang lib.datalist.unzip lib.datalist.unzip3 lib.datalist.zip lib.datalist.zip3 lib.datalist.zipwith lib.datalist.zipwith3 lib.datalist.lines lib.datalist.unlines lib.datalist.unwords lib.datalist.words
-- Report 2010 20: Data.List exports the Prelude's list functions and its own new ones, each with the meaning its
-- prose gives; each taken here through `L.`, so that it is Data.List's export and not the Prelude's that is named.
module Main (main) where

import qualified Data.List as L

main :: IO ()
main = do
  let xs = [3, 1, 2] :: [Int]
  print (L.head xs, L.init xs, L.last xs, L.length xs, L.null xs, L.null ([] :: [Int]), xs L.++ [4], L.tail xs)
  print (L.intercalate ", " ["a", "b", "c"], L.map (* 2) xs, L.reverse xs)
  print (L.permutations "abc", L.subsequences "abc")
  print (L.foldl (-) 10 xs, L.foldl1 (-) xs, L.foldr (-) 10 xs, L.foldr1 (-) xs)
  print (L.all even xs, L.and [True, False], L.any even xs, L.or [False, True])
  print (L.concat ["ab", "cd"], L.concatMap show xs, L.maximum xs, L.minimum xs, L.product xs, L.sum xs)
  print (L.scanl (+) 0 xs, L.scanl1 (+) xs, L.scanr (+) 0 xs, L.scanr1 (+) xs)
  print (L.take 7 (L.cycle xs), L.take 4 (L.iterate (* 2) 1 :: [Int]), L.take 2 (L.repeat 'x'), L.replicate 3 'y')
  print (L.break (> 1) xs, L.drop 1 xs, L.dropWhile (> 1) xs, L.span (> 1) xs, L.splitAt 2 xs)
  print (L.stripPrefix "foo" "foobar", L.stripPrefix "x" "foobar", L.take 2 xs, L.takeWhile (> 1) xs)
  print (L.isInfixOf "oba" "foobar", L.isInfixOf "abo" "foobar", L.elem 2 xs, L.notElem 2 xs)
  print (L.lookup 2 (L.zip xs "abc"), L.lookup 5 (L.zip xs "abc"), L.filter odd xs, xs L.!! 1)
  print (L.unzip [(1 :: Int, 'a'), (2, 'b')], L.unzip3 [(1 :: Int, 'a', True)], L.zip3 xs "ab" [False])
  print (L.zipWith (+) xs [10, 20], L.zipWith3 (\a b c -> a + b + c) xs xs xs)
  print (L.lines "a\nb\n\nc", L.unlines ["a", "b"], L.unwords ["a", "b"], L.words " a  b\tc\n")
