module Main (main) where
foreign import ccall "sin" c_sin :: Double -> Double
main :: IO ()
main = print 1
