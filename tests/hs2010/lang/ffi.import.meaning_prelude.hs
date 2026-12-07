-- rows: ffi.decl.import ffi.decl.import.defines ffi.decl.safety ffi.decl.entity.string ffi.ccall.required ffi.ccall.impent ffi.ccall.static.default ffi.ccall.cid.default ffi.lex.chname ffi.type.arity ffi.type.basic ffi.type.grammar N25 ffi.type.pass ffi.ccall.prototype
-- Report 8.4 and 8.5.1: ccall imports of C's library at the Prelude's basic foreign types and Foreign.Ptr's, each
-- defining its variable at its type: an entity with a header (chname), `static`, `&`-less, empty and omitted (the C
-- name the variable's), `safe` and `unsafe`, arities 0 to 2, results (), IO t and pure; a Float passed as a float
-- with no promotion (sqrtf, ldexpf), a Char as an int (toupper), a Bool from an int (isdigit), Int as C's long.
module Main (main) where

import Foreign.Ptr (Ptr)

foreign import ccall "math.h sin" c_sin :: Double -> Double
foreign import ccall safe "static stdlib.h labs" c_labs :: Int -> Int
foreign import ccall unsafe "math.h sqrtf" c_sqrtf :: Float -> Float
foreign import ccall "math.h ldexpf" c_ldexpf :: Float -> Int -> Float
foreign import ccall "ctype.h toupper" c_toupper :: Char -> Char
foreign import ccall "ctype.h isdigit" c_isdigit :: Char -> Bool
foreign import ccall "" labs :: Int -> Int
foreign import ccall llabs :: Int -> Int
foreign import ccall "stdlib.h malloc" c_malloc :: Int -> IO (Ptr Int)
foreign import ccall "stdlib.h free" c_free :: Ptr Int -> IO ()

main :: IO ()
main = do
  print (c_sin 0)
  print (c_labs (-42), labs (-1), llabs (-9000000000))
  print (c_sqrtf 2.25, c_ldexpf 0.75 3)
  putStrLn (map c_toupper "ccall")
  print (map c_isdigit "a1")
  p <- c_malloc 16
  c_free p
  putStrLn "malloc and free"
