-- EmptyCase: `case e of {}`, a `case` of no alternatives, forces its
-- scrutinee and has any type, so a type with no constructors (EmptyDataDecls,
-- Haskell 2010's 4.2.1) has its absurd; `\case {}` too, with LambdaCase. The
-- last line forces `undefined` through it. GHC 9.4.7 prints the same.
module Main (main) where

data Void
newtype Wrap = Wrap Void

absurd :: Void -> a
absurd v = case v of {}

vacuous :: Wrap -> b
vacuous = \case {}

pick :: Either Void Int -> Int
pick (Left v) = absurd v
pick (Right n) = n

-- of no signature, its type the checker's
also v = case v of
           {}

main :: IO ()
main = do
  print (map pick [Right 1, Right 2])
  print (either absurd id (Right 'x' :: Either Void Char))
  print (length [absurd undefined :: Int, vacuous undefined, also undefined])
  putStrLn (const "a case of no alternatives, not forced" (absurd undefined :: String))
  print (absurd (undefined :: Void) :: Int)
