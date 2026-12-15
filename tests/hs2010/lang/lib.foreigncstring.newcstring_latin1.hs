-- rows: lib.foreigncstring.export.cstring lib.foreigncstring.export.cstringlen lib.foreigncstring.export.cwstring lib.foreigncstring.export.cwstringlen lib.foreigncstring.type.cstring lib.foreigncstring.type.cstringlen lib.foreigncstring.charisrepresentable lib.foreigncstring.export.charisrepresentable lib.foreigncstring.export.newcstring lib.foreigncstring.export.newcstringlen lib.foreigncstring.export.peekcstring lib.foreigncstring.export.peekcstringlen lib.foreigncstring.export.withcstring lib.foreigncstring.export.withcstringlen lib.foreigncstring.newcstringlen lib.foreigncstring.peekcstring lib.foreigncstring.peekcstringlen lib.foreigncstring.withcstring lib.foreigncstring.withcstringlen lib.foreigncstring.castcchartochar lib.foreigncstring.castchartocchar lib.foreigncstring.castchartocschar lib.foreigncstring.castchartocuchar lib.foreigncstring.castcschartochar lib.foreigncstring.castcuchartochar lib.foreigncstring.export.castcchartochar lib.foreigncstring.export.castchartocchar lib.foreigncstring.export.castchartocschar lib.foreigncstring.export.castchartocuchar lib.foreigncstring.export.castcschartochar lib.foreigncstring.export.castcuchartochar lib.foreigncstring.export.newcastring lib.foreigncstring.export.newcastringlen lib.foreigncstring.export.peekcastring lib.foreigncstring.export.peekcastringlen lib.foreigncstring.export.withcastring lib.foreigncstring.export.withcastringlen lib.foreigncstring.newcastring lib.foreigncstring.newcastringlen lib.foreigncstring.peekcastring lib.foreigncstring.peekcastringlen lib.foreigncstring.withcastring lib.foreigncstring.withcastringlen lib.foreigncstring.export.newcwstring lib.foreigncstring.export.newcwstringlen lib.foreigncstring.export.peekcwstring lib.foreigncstring.export.peekcwstringlen lib.foreigncstring.export.withcwstring lib.foreigncstring.export.withcwstringlen lib.foreigncstring.newcwstring lib.foreigncstring.newcwstringlen lib.foreigncstring.peekcwstring lib.foreigncstring.peekcwstringlen lib.foreigncstring.type.cwstring lib.foreigncstring.type.cwstringlen lib.foreigncstring.withcwstring lib.foreigncstring.withcwstringlen
-- Report 2010 27: Foreign.C.String's C strings, Latin-1 as base 4.3's (27.1.1's functions those of 27.1.2), read
-- and written by C's own strlen and strchr; its wide strings, UTF-16 where wchar_t is 16 bits and UTF-32 where it
-- is 32, read by C's wcslen; and the casts of 27.1.2. Its lines are the same under every profile.
import Foreign.C.String
import Foreign.C.Types
import Foreign.Ptr (Ptr, nullPtr, minusPtr)
import Foreign.Storable (sizeOf, peekElemOff)
import Foreign.Marshal.Alloc (free)
import Data.Char (chr, ord)

foreign import ccall unsafe "string.h strlen" c_strlen :: CString -> IO CSize
foreign import ccall unsafe "string.h strchr" c_strchr :: CString -> CInt -> IO CString
foreign import ccall unsafe "wchar.h wcslen" c_wcslen :: CWString -> IO CSize

say :: [String] -> IO ()
say = putStrLn . unwords

main :: IO ()
main = do
  -- 27.1.1: new, peek, with, and their Len forms
  p <- newCString "hello, world"
  n <- c_strlen p
  s <- peekCString p
  q <- c_strchr p (fromIntegral (ord ','))
  t <- peekCString q
  say ["newCString", show n, show s, show (q `minusPtr` p), show t]
  free p
  (p2, l2) <- newCStringLen "a\0b"
  s2 <- peekCStringLen (p2, l2)
  s2' <- peekCString p2
  say ["newCStringLen", show l2, show s2, show s2']
  free p2
  r <- withCString "caf\233" (\c -> c_strlen c >>= \m -> peekCString c >>= \u -> return (m, u))
  say ["withCString", show r]
  r2 <- withCStringLen "x\0yz" (\(c, m) -> peekCStringLen (c, m) >>= \u -> c_strlen c >>= \k -> return (m, u, k))
  say ["withCStringLen", show r2]
  e <- withCString "" (\c -> c_strlen c >>= \m -> peekCString c >>= \u -> return (m, u))
  say ["empty", show e]
  rs <- mapM charIsRepresentable ['a', '\255', '\256', '\x1F600']
  say ["charIsRepresentable", show rs]
  -- a character past 255 is cut to its low byte
  cut <- withCString "\x101\x1FF" peekCString
  say ["cut", show cut]
  -- 27.1.2: the CAString forms and the casts
  a <- newCAString "ABC"
  as <- peekCAString a
  ak <- c_strlen a
  say ["newCAString", show as, show ak]
  free a
  (a2, al) <- newCAStringLen "AB\0C"
  as2 <- peekCAStringLen (a2, al)
  say ["newCAStringLen", show al, show as2]
  free a2
  w <- withCAString "xyz" peekCAString
  w2 <- withCAStringLen "x\0y" peekCAStringLen
  say ["withCAString", show w, show w2]
  let latin1 = map chr [0 .. 255]
  say ["castCChar", show (map (castCCharToChar . castCharToCChar) latin1 == latin1)]
  say ["castCUChar", show (map (castCUCharToChar . castCharToCUChar) latin1 == latin1),
       show (castCharToCUChar '\200'), show (castCUCharToChar 233)]
  say ["castCSChar", show (map (castCSCharToChar . castCharToCSChar) latin1 == latin1),
       show (castCharToCSChar '\200'), show (castCSCharToChar (-23))]
  -- 27.2: wide strings
  let wide = "w\233\x3bb\x1F600!"
      units = if sizeOf (0 :: CWchar) == 2 then 6 else 5
  ws <- newCWString wide
  wn <- c_wcslen ws
  wt <- peekCWString ws
  say ["newCWString", show (fromIntegral wn == units), show (wt == wide), show (length wt)]
  free ws
  (wp, wl) <- newCWStringLen ("a\0" ++ wide)
  wu <- peekCWStringLen (wp, wl)
  say ["newCWStringLen", show (wl == units + 2), show (wu == "a\0" ++ wide)]
  free wp
  wr <- withCWString wide (\c -> c_wcslen c >>= \m -> peekCWString c >>= \u ->
                                return (fromIntegral m == units, u == wide))
  say ["withCWString", show wr]
  wr2 <- withCWStringLen wide (\(c, m) -> peekCWStringLen (c, m) >>= \u -> return (m == units, u == wide))
  say ["withCWStringLen", show wr2]
  -- a code unit read back is the Char of its value
  v <- withCWString "Az" (\c -> peekElemOff c 1)
  say ["unit", show (v == fromIntegral (ord 'z'))]
