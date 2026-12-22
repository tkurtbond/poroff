MODULE Utf8Pub;
(* Utf8Pub: writes eqnchar's table of UTF-8 characters, pub/utf-8, on
   standard output, from pounicode's Unicode tables (the user's #4b of
   2026-12-13, PLAN.md, Phase 10.1, chunk 3). tools/mkutf8pub builds it
   and runs it.

   Ported from heirloom-doctools' eqn/eqnchar.d/genutf8.c, at 2e9b0c6,
   in the public domain. Its header:

	Generate a table of UTF-8 characters.

	Copyright (C) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Public Domain

	Sccsid @(#)genutf8.c	1.1 (gritter) 9/13/05

   The C writes the code points U+0000 to U+FFFF sixteen to a line, each
   in a field of four columns: the controls by name, a character
   iswprint takes by itself, any other code point as blanks; and it
   takes a character's width in the field from wcwidth, 0 counted as 1.
   It is run in glibc's en_US.UTF-8, so the table is that glibc's
   Unicode. Here the same two functions are made from pounicode's
   general category and East Asian width, by the rules glibc's
   localedata/unicode-gen/utf8_gen.py uses to make its tables: with
   the Unicode of glibc 2.43 put in, they give the C's table on Fedora
   byte for byte (2026-12-13), and with pounicode's they give its
   later Unicode. *)

IMPORT Unicode, Utf8, RoffOut;

CONST last = 0FFFFH;  (* the C's last code point *)

VAR
  (* the names of the C0 controls, as the C writes them *)
  ctl: ARRAY 32, 4 OF CHAR;
  r: Utf8.Rune;
  i, n: INTEGER;

(* iswprint in glibc: a code point assigned, and not a control, a
   surrogate or a line or paragraph separator. Private use counts. *)
PROCEDURE Printable(r: Utf8.Rune): BOOLEAN;
  VAR c: INTEGER;
BEGIN
  c := Unicode.Category(r);
  RETURN (c # Unicode.Cn) & (c # Unicode.Cc) & (c # Unicode.Cs)
    & (c # Unicode.Zl) & (c # Unicode.Zp)
END Printable;

(* wcwidth in glibc of a printable code point (utf8_gen.py) *)
PROCEDURE Width(r: Utf8.Rune): INTEGER;
  VAR c, w: INTEGER;
BEGIN
  c := Unicode.Category(r);
  IF (c = Unicode.Mn) OR (c = Unicode.Me) THEN RETURN 0
  ELSIF c = Unicode.Cf THEN
    (* the soft hyphen, the prepended concatenation marks (which show
       before the digits they govern) and the interlinear annotation
       marks are seen; the other format characters are not *)
    IF (r = 0ADH) OR (r >= 600H) & (r <= 605H) OR (r = 6DDH)
      OR (r = 70FH) OR (r >= 890H) & (r <= 891H) OR (r = 8E2H)
      OR (r >= 0FFF9H) & (r <= 0FFFBH) THEN RETURN 1
    ELSE RETURN 0
    END
  ELSIF (r >= 1160H) & (r <= 11FFH) OR (r >= 0D7B0H) & (r <= 0D7FFH) THEN
    RETURN 0  (* Hangul's medial vowels and final consonants join the
      syllable before them *)
  ELSIF (r = 3164H) OR (r = 0FFA0H) THEN RETURN 0  (* Hangul fillers *)
  ELSIF (r >= 3248H) & (r <= 324FH) THEN RETURN 2  (* circled numbers on
      black squares, wide though their East Asian width is A *)
  END;
  w := Unicode.EastAsianWidth(r);
  IF (w = Unicode.widthW) OR (w = Unicode.widthF) THEN RETURN 2
  ELSE RETURN 1
  END
END Width;

PROCEDURE Hex4(r: Utf8.Rune);
  VAR k, d: INTEGER;
BEGIN
  FOR k := 3 TO 0 BY -1 DO
    d := SHORT(ASH(r, -4 * k) MOD 16);
    IF d < 10 THEN RoffOut.Char(CHR(ORD("0") + d))
    ELSE RoffOut.Char(CHR(ORD("A") + d - 10))
    END
  END
END Hex4;

(* writes s, returning its length *)
PROCEDURE Name(s: ARRAY OF CHAR): INTEGER;
  VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE s[k] # 0X DO RoffOut.Char(s[k]); INC(k) END;
  RETURN k
END Name;

PROCEDURE Rune(r: Utf8.Rune);
  VAR s: ARRAY 8 OF CHAR; k: LONGINT;
BEGIN
  k := 0;
  IF Utf8.Encode(r, s, k) THEN RoffOut.Bytes(s, k) END
END Rune;

PROCEDURE SetNames;
BEGIN
  ctl[0] := "nul"; ctl[1] := "soh"; ctl[2] := "stx"; ctl[3] := "etx";
  ctl[4] := "eot"; ctl[5] := "enq"; ctl[6] := "ack"; ctl[7] := "bel";
  ctl[8] := "bs"; ctl[9] := "ht"; ctl[10] := "nl"; ctl[11] := "vt";
  ctl[12] := "np"; ctl[13] := "cr"; ctl[14] := "so"; ctl[15] := "si";
  ctl[16] := "dle"; ctl[17] := "dc1"; ctl[18] := "dc2"; ctl[19] := "dc3";
  ctl[20] := "dc4"; ctl[21] := "nak"; ctl[22] := "syn"; ctl[23] := "etb";
  ctl[24] := "can"; ctl[25] := "em"; ctl[26] := "sub"; ctl[27] := "esc";
  ctl[28] := "fs"; ctl[29] := "gs"; ctl[30] := "rs"; ctl[31] := "us"
END SetNames;

BEGIN
  SetNames;
  FOR r := 0 TO last DO
    IF r MOD 16 = 0 THEN RoffOut.String("U+"); Hex4(r); RoffOut.String("  ") END;
    IF r < 20H THEN n := Name(ctl[r])
    ELSIF r = 7FH THEN n := Name("del")
    ELSIF (r >= 80H) & (r < 0A0H) THEN n := Name("CTL")
    ELSIF Printable(r) THEN
      n := Width(r);
      IF n = 0 THEN n := 1 END;
      Rune(r)
    ELSE n := 0
    END;
    FOR i := n TO 3 DO RoffOut.Char(" ") END;
    IF (r + 1) MOD 16 = 0 THEN RoffOut.Ln END
  END;
  RoffOut.Flush
END Utf8Pub.
