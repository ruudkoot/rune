-- 8.4.2's basic foreign types the Prelude has, each as an argument and a result (none of E10's programs has Bool,
-- Float or Char, W4): Char as C's int (toupper, isalpha), Bool as HsBool, an int (isalpha's result; abs of a Bool),
-- Float as C's float with no promotion (8.5.1: sqrtf, fabsf, ldexpf), Double, Int as C's long (labs), and a static
-- import of a nullary function at a non-function type (8.5.1: getpid, called once, its value shared); C's output and
-- Haskell's each flushed before the other's.
module Main (main) where

import System.IO (hFlush, stdout)

foreign import ccall "ctype.h toupper" c_toupper :: Char -> Char
foreign import ccall "ctype.h isalpha" c_isalpha :: Char -> Bool
foreign import ccall "stdlib.h abs" boolAbs :: Bool -> Bool
foreign import ccall "math.h sqrtf" c_sqrtf :: Float -> Float
foreign import ccall "math.h fabsf" c_fabsf :: Float -> Float
foreign import ccall "math.h ldexpf" c_ldexpf :: Float -> Int -> Float
foreign import ccall "math.h hypot" c_hypot :: Double -> Double -> Double
foreign import ccall "stdlib.h labs" c_labs :: Int -> Int
foreign import ccall "unistd.h getpid" c_getpid :: Int
foreign import ccall "stdio.h putchar" c_putchar :: Char -> IO Char
foreign import ccall "stdio.h fflush" c_fflush :: Int -> IO Int

main :: IO ()
main = do
  putStrLn (map c_toupper "foreign")
  print (map c_isalpha "a1_Z")
  print (boolAbs True, boolAbs False)
  print (c_sqrtf 6.25, c_fabsf (-1.5), c_ldexpf 1.5 4)
  print (c_hypot 3 4)
  print (c_labs (-1234567890123))
  print (c_getpid == c_getpid, c_getpid > 0)
  hFlush stdout
  c <- c_putchar 'C'
  _ <- c_putchar '\n'
  _ <- c_fflush 0
  print c
