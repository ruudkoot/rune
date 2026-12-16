{-# LANGUAGE Haskell2010 #-}
module Main (main) where
import Shapes

name :: Shape -> String
name (Shape n _) = n
name (Named a) = "named " ++ show (area (Named a))

tagged :: Tagged Bool -> String
tagged (Tagged x) = show x

main :: IO ()
main = do
  mapM_ (\s -> putStrLn (name s ++ " " ++ show (area s))) describe
  putStrLn (tagged (Tagged "hidden") ++ " " ++ tagged (Tagged (Just 'c')))
