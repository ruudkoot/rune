-- Module Foreign.C.String, chapter 27 of the Haskell 2010 Report, which
-- prints no code for it: base 4.3's, its functions over Foreign.Storable
-- and Foreign.Marshal.Alloc (the haskell2010 roadmap's M16), as
-- provenance.tsv says. A modified version of the Report and of base, which
-- does not define Haskell 2010: LICENSE says what was changed.
--
-- A C string is Latin-1, as base 4.3's: the functions of 27.1.1 are those
-- of 27.1.2, as 27.1.1 says they currently are, and a character past the
-- first 256 is cut to its low byte by castCharToCChar, as base's is. A
-- wide string is UTF-16 where the profile's wchar_t is 16 bits (windows32
-- and windows64, Foreign.C.Types) and UTF-32 where it is 32, as base's is
-- on Windows and elsewhere. Where storage cannot be had, newCString and
-- withCString and their kin raise an IOError, as base's do, where
-- Foreign.Marshal.Alloc's give nullPtr (31).

module Foreign.C.String (
    CString, CStringLen, peekCString, peekCStringLen, newCString,
    newCStringLen, withCString, withCStringLen, charIsRepresentable,
    castCharToCChar, castCCharToChar, castCharToCUChar, castCUCharToChar,
    castCharToCSChar, castCSCharToChar, peekCAString, peekCAStringLen,
    newCAString, newCAStringLen, withCAString, withCAStringLen, CWString,
    CWStringLen, peekCWString, peekCWStringLen, newCWString,
    newCWStringLen, withCWString, withCWStringLen
  ) where

import Data.Char (chr, ord)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Storable (Storable(sizeOf, peekElemOff, pokeElemOff))
import Foreign.Marshal.Alloc (mallocBytes, allocaBytes)
import Foreign.C.Types (CChar, CUChar, CSChar, CWchar)

-- ---- 27.1, C strings ----

type CString    = Ptr CChar
type CStringLen = (Ptr CChar, Int)

-- ---- 27.1.1, the locale's encoding: Latin-1's, base's ----

peekCString :: CString -> IO String
peekCString = peekCAString

peekCStringLen :: CStringLen -> IO String
peekCStringLen = peekCAStringLen

newCString :: String -> IO CString
newCString = newCAString

newCStringLen :: String -> IO CStringLen
newCStringLen = newCAStringLen

withCString :: String -> (CString -> IO a) -> IO a
withCString = withCAString

withCStringLen :: String -> (CStringLen -> IO a) -> IO a
withCStringLen = withCAStringLen

charIsRepresentable :: Char -> IO Bool
charIsRepresentable c = return (ord c < 256)

-- ---- 27.1.2, 8-bit characters ----

castCCharToChar :: CChar -> Char
castCCharToChar ch = chr (fromIntegral (fromIntegral ch :: Word8))

castCharToCChar :: Char -> CChar
castCharToCChar ch = fromIntegral (ord ch)

castCUCharToChar :: CUChar -> Char
castCUCharToChar ch = chr (fromIntegral (fromIntegral ch :: Word8))

castCharToCUChar :: Char -> CUChar
castCharToCUChar ch = fromIntegral (ord ch)

castCSCharToChar :: CSChar -> Char
castCSCharToChar ch = chr (fromIntegral (fromIntegral ch :: Word8))

castCharToCSChar :: Char -> CSChar
castCharToCSChar ch = fromIntegral (ord ch)

peekCAString :: CString -> IO String
peekCAString cp = lengthArray0 nUL cp >>= \l -> peekCAStringLen (cp, l)

peekCAStringLen :: CStringLen -> IO String
peekCAStringLen (cp, len) = fmap (map castCCharToChar) (peekArray len cp)

newCAString :: String -> IO CString
newCAString = newArray0 nUL . map castCharToCChar

newCAStringLen :: String -> IO CStringLen
newCAStringLen = newArrayLen . map castCharToCChar

withCAString :: String -> (CString -> IO a) -> IO a
withCAString = withArray0 nUL . map castCharToCChar

withCAStringLen :: String -> (CStringLen -> IO a) -> IO a
withCAStringLen str f = withArrayLen (map castCharToCChar str) (\len p -> f (p, len))

-- C's end of a string
nUL :: CChar
nUL = 0

-- ---- 27.2, C wide strings ----

type CWString    = Ptr CWchar
type CWStringLen = (Ptr CWchar, Int)

peekCWString :: CWString -> IO String
peekCWString cp = lengthArray0 wNUL cp >>= \l -> peekCWStringLen (cp, l)

peekCWStringLen :: CWStringLen -> IO String
peekCWStringLen (cp, len) = fmap cWcharsToChars (peekArray len cp)

newCWString :: String -> IO CWString
newCWString = newArray0 wNUL . charsToCWchars

newCWStringLen :: String -> IO CWStringLen
newCWStringLen = newArrayLen . charsToCWchars

withCWString :: String -> (CWString -> IO a) -> IO a
withCWString = withArray0 wNUL . charsToCWchars

withCWStringLen :: String -> (CWStringLen -> IO a) -> IO a
withCWStringLen str f = withArrayLen (charsToCWchars str) (\len p -> f (p, len))

wNUL :: CWchar
wNUL = 0

-- whether the profile's wchar_t is 16 bits, and a wide string UTF-16
utf16 :: Bool
utf16 = sizeOf wNUL == 2

-- base's: on UTF-16, a code unit of a broken pair is the Char of its
-- value, in the surrogates' range
cWcharsToChars :: [CWchar] -> [Char]
cWcharsToChars
  | utf16     = map chr . fromUTF16 . map fromIntegral
  | otherwise = map (chr . fromIntegral)
  where
    fromUTF16 (c1 : c2 : wcs)
      | 0xd800 <= c1 && c1 <= 0xdbff && 0xdc00 <= c2 && c2 <= 0xdfff =
          ((c1 - 0xd800) * 0x400 + (c2 - 0xdc00) + 0x10000) : fromUTF16 wcs
    fromUTF16 (c : wcs) = c : fromUTF16 wcs
    fromUTF16 [] = []

charsToCWchars :: [Char] -> [CWchar]
charsToCWchars
  | utf16     = foldr utf16Char [] . map ord
  | otherwise = map (fromIntegral . ord)
  where
    utf16Char c wcs
      | c < 0x10000 = fromIntegral c : wcs
      | otherwise   = let c' = c - 0x10000
                      in fromIntegral (c' `div` 0x400 + 0xd800) :
                         fromIntegral (c' `mod` 0x400 + 0xdc00) : wcs

-- ---- arrays, as Foreign.Marshal.Array's (32) ----

-- the elements before the first marker
lengthArray0 :: (Storable a, Eq a) => a -> Ptr a -> IO Int
lengthArray0 marker p = loop 0
  where
    loop i = i `seq` peekElemOff p i >>= \x -> if x == marker then return i else loop (i + 1)

-- the first n elements, read from the last
peekArray :: Storable a => Int -> Ptr a -> IO [a]
peekArray n p
  | n <= 0    = return []
  | otherwise = loop [] (n - 1)
  where
    loop acc i = peekElemOff p i >>= \x ->
                 if i == 0 then return (x : acc) else loop (x : acc) (i - 1)

-- the elements written from p, and how many
pokeArray :: Storable a => Ptr a -> [a] -> IO Int
pokeArray p = go 0
  where
    go n []       = return n
    go n (x : xs) = n `seq` pokeElemOff p n x >> go (n + 1) xs

-- storage of n elements like x, C's, or an IOError
mallocArray :: Storable a => a -> Int -> IO (Ptr a)
mallocArray x n = mallocBytes (n * sizeOf x) >>= \p -> if p == nullPtr then exhausted "malloc" else return p

-- storage of n elements like x, Rune's, released as f ends, or an IOError
allocaArray :: Storable a => a -> Int -> (Ptr a -> IO b) -> IO b
allocaArray x n f = allocaBytes (n * sizeOf x) (\p -> if p == nullPtr then exhausted "alloca" else f p)

exhausted :: String -> IO a
exhausted what = ioError (userError ("Foreign.C.String: " ++ what ++ ": out of memory"))

newArray0 :: Storable a => a -> [a] -> IO (Ptr a)
newArray0 marker xs =
  mallocArray marker (length xs + 1) >>= \p ->
  pokeArray p xs >>= \n -> pokeElemOff p n marker >> return p

newArrayLen :: Storable a => [a] -> IO (Ptr a, Int)
newArrayLen xs =
  mallocArray (elemOf xs) (max 1 (length xs)) >>= \p ->
  pokeArray p xs >>= \n -> return (p, n)

withArray0 :: Storable a => a -> [a] -> (Ptr a -> IO b) -> IO b
withArray0 marker xs f =
  allocaArray marker (length xs + 1) (\p -> pokeArray p xs >>= \n -> pokeElemOff p n marker >> f p)

withArrayLen :: Storable a => [a] -> (Int -> Ptr a -> IO b) -> IO b
withArrayLen xs f =
  allocaArray (elemOf xs) (max 1 (length xs)) (\p -> pokeArray p xs >>= \n -> f n p)

-- a stand-in of the list's elements' type, for sizeOf, which reads none
elemOf :: [a] -> a
elemOf _ = undefined
