-- rows: dec.data.empty.kind dec.data.basic.h2010
-- Report 2010 4.2.1: `data [context =>] simpletype [= constrs] [deriving]`, a type with no constructors (data T, data
-- T a), its parameter's kind inferred as any data type's (*); its values are bottoms alone, which a program can pass
-- about, count in a list, and match with a wildcard or a variable without forcing them.
module Main (main) where

data Void
data Phantom a
newtype Wrap = Wrap Void

absurd :: Void -> a
absurd v = v `seq` error "absurd: a value of Void"

count :: Phantom a -> Int
count _ = 1

unwrap :: Wrap -> Void
unwrap (Wrap v) = v

pick :: Either Void Int -> Int
pick (Left v) = absurd v
pick (Right n) = n

main :: IO ()
main = do
  print (count (undefined :: Phantom Bool), count (undefined :: Phantom [Int]))
  print (length ([] :: [Void]), length [undefined :: Void, undefined])
  putStrLn (case (undefined :: Void) of _ -> "a wildcard forces nothing")
  print (pick (Right 3))
