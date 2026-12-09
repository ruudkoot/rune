-- Report 4.6 and 4.2.1 (the haskell2010 roadmap's D47): a parameter whose kind only the datatype's context fixes.
-- Ref's r is of kind * -> * by new's signature, so HT's r is too, though no field of HT has it; matching against HT
-- gives rise to Ref r. The same of a newtype's context (NT), and of a context of two classes (Two).
module Main (main) where

class Ref r where
  new :: a -> r a

instance Ref Maybe where
  new = Just

instance Ref [] where
  new x = [x]

class Box b where
  unbox :: b a -> a

instance Box Maybe where
  unbox (Just x) = x

data Ref r => HT r = HT Int

newtype Ref r => NT r = NT Int

data (Ref r, Box r) => Two r = Two Int Int

count :: Ref r => HT r -> Int
count (HT n) = n

countN :: Ref r => NT r -> Int
countN (NT n) = n

total :: (Ref r, Box r) => Two r -> Int
total (Two a b) = a + b

main :: IO ()
main = do
  print (count (HT 3 :: HT Maybe), count (HT 4 :: HT []))
  print (countN (NT 5 :: NT []))
  print (total (Two 6 7 :: Two Maybe))
  print (new 'x' :: Maybe Char, unbox (new 'y' :: Maybe Char))
