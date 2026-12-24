MODULE TroffPic;
(*
 * Copyright (c) 2015, Carsten Kunze
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *
 * 1. Redistributions of source code must retain the above copyright notice,
 *    this list of conditions and the following disclaimer.
 *
 * 2. Redistributions in binary form must reproduce the above copyright notice,
 *    this list of conditions and the following disclaimer in the documentation
 *    and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 * AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
 * LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
 * CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
 * SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
 * INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
 * CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
 * ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
 * POSSIBILITY OF SUCH DAMAGE.
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffPic: nroff's pictures on lp and in UTF-8. Between .PS and the
   ".if n .do" that pic -n ends a picture with, every "-" and "|" set
   (on UTF-8, U+2500 and U+2502) is kept by where it is, and at the
   end, or at the page's end, each line's end that meets another is
   drawn again as a corner, "+" on lp, a box-drawing corner in UTF-8,
   pushed back as text lines over what was output. From
   heirloom-doctools' troff/nroff.d/draw.c (storechar, npic, postproc,
   chkcoord, drawat) and the NROFF parts of n1.c's mainloop and n7.c's
   storeline and eject, under draw.c's licence, BSD 2-Clause, above.

   The C keeps the characters in an AVL tree keyed by row and column
   packed into a long; here they are in an array kept sorted by the
   same key, compared as the C compares it, so the corners are pushed
   back in the C's order. *)

IMPORT SYSTEM, C := TroffChars, Dev := TroffDev, I := TroffInput,
  N := TroffNum, E := TroffEnv, R := TroffRegs, O := TroffOut,
  T := TroffMain;

TYPE
  Tchar = C.Tchar;
  Keys = POINTER TO ARRAY OF HUGEINT;
  Chars = POINTER TO ARRAY OF Tchar;

VAR
  ndraw-: BOOLEAN;  (* a picture's characters are being kept *)
  ndo: BOOLEAN;  (* a .do ended the picture: npic(0) at the main
    loop's next line, the C's mainloop's ndo *)
  keys: Keys;  (* the characters' places, sorted *)
  chars: Chars;  (* the characters, by their places' order *)
  n: INTEGER;  (* how many are kept *)

(* XY2KEY: row in the high half, or'd with col sign-extended, as the
   C makes it *)
PROCEDURE Key(row, col: INTEGER): HUGEINT;
BEGIN
  RETURN SYSTEM.VAL(HUGEINT,
    SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(LONG(row), 32))
    + SYSTEM.VAL(SYSTEM.SET64, LONG(col)))
END Key;

(* A 32-bit half of a key as the C's int takes it *)
PROCEDURE Int32(k: HUGEINT): INTEGER;
BEGIN
  k := SYSTEM.VAL(HUGEINT, SYSTEM.VAL(SYSTEM.SET64, k) * {0..31});
  IF k >= 80000000H THEN DEC(k, 100000000H) END;
  RETURN SHORT(k)
END Int32;

(* bst_srch: k's index, or -1-(where it would go) if it isn't kept *)
PROCEDURE Find(k: HUGEINT): INTEGER;
VAR lo, hi, m: INTEGER;
BEGIN
  lo := 0; hi := n;
  WHILE lo < hi DO
    m := (lo + hi) DIV 2;
    IF keys[m] < k THEN lo := m + 1
    ELSIF keys[m] > k THEN hi := m
    ELSE RETURN m
    END
  END;
  RETURN -1 - lo
END Find;

(* The line characters: DASH and BAR *)
PROCEDURE Dash(): INTEGER;
BEGIN
  IF Dev.dev.utf8 THEN RETURN C.Cbits(I.setuc0(2500H)) END;
  RETURN ORD("-")
END Dash;

PROCEDURE Bar(): INTEGER;
BEGIN
  IF Dev.dev.utf8 THEN RETURN C.Cbits(I.setuc0(2502H)) END;
  RETURN ORD("|")
END Bar;

(* storechar: c kept at row and col if it is a line character and
   nothing is kept there yet *)
PROCEDURE Store*(c: Tchar; row, col: INTEGER);
VAR s, j, k: INTEGER; nk: Keys; nc: Chars; key: HUGEINT;
BEGIN
  s := C.Cbits(c);
  IF (s # Dash()) & (s # Bar()) THEN RETURN END;
  key := Key(row, col);
  j := Find(key);
  IF j >= 0 THEN RETURN END;
  j := -1 - j;
  IF n = LEN(keys^) THEN
    NEW(nk, 2 * n); NEW(nc, 2 * n);
    FOR k := 0 TO n - 1 DO nk[k] := keys[k]; nc[k] := chars[k] END;
    keys := nk; chars := nc
  END;
  FOR k := n - 1 TO j BY -1 DO
    keys[k + 1] := keys[k]; chars[k + 1] := chars[k]
  END;
  keys[j] := key; chars[j] := c;
  INC(n)
END Store;

(* s with t added at its end *)
PROCEDURE Add(VAR s: ARRAY OF CHAR; t-: ARRAY OF CHAR);
VAR j, k: INTEGER;
BEGIN
  j := 0; WHILE s[j] # 0X DO INC(j) END;
  k := 0;
  WHILE t[k] # 0X DO s[j] := t[k]; INC(j); INC(k) END;
  s[j] := 0X
END Add;

(* s with v's decimal added at its end *)
PROCEDURE AddInt(VAR s: ARRAY OF CHAR; v: INTEGER);
VAR d: ARRAY 12 OF CHAR; i, j: INTEGER; m: LONGINT;
BEGIN
  j := 0; WHILE s[j] # 0X DO INC(j) END;
  IF v < 0 THEN s[j] := "-"; INC(j) END;
  m := ABS(LONG(v)); i := 0;
  REPEAT d[i] := CHR(ORD("0") + m MOD 10); m := m DIV 10; INC(i) UNTIL m = 0;
  WHILE i > 0 DO DEC(i); s[j] := d[i]; INC(j) END;
  s[j] := 0X
END AddInt;

(* drawat: the corner s (in UTF-8; "+" on lp) at x and y, pushed back
   as a line set over the one before *)
PROCEDURE DrawAt(x, y: INTEGER; s-: ARRAY OF CHAR);
VAR buf: ARRAY 100 OF CHAR; nl: R.Reg; lf: ARRAY 2 OF CHAR;
BEGIN
  x := x - (O.po + E.env.in + E.env.ne);
  nl := R.Get(R.NL);
  y := y - nl.val;
  lf[0] := 0AX; lf[1] := 0X;
  buf := ".sp -1"; Add(buf, lf); I.CPushback(buf);
  buf := "";
  IF x # 0 THEN Add(buf, "\h'"); AddInt(buf, x); Add(buf, "u'") END;
  IF y # 0 THEN Add(buf, "\v'"); AddInt(buf, y); Add(buf, "u'") END;
  IF Dev.dev.utf8 THEN Add(buf, s) ELSE Add(buf, "+") END;
  Add(buf, lf);
  I.CPushback(buf)
END DrawAt;

(* chkcoord: the character at k, if a line's end, drawn again as the
   corner its neighbours make. e has a nibble for each of the eight
   neighbours, the row above first, 1 for a bar and 2 for a dash; c is
   the character itself's. *)
PROCEDURE CheckCorner(k: HUGEINT);
CONST
  DownRight = "\U'250C'"; DownLeft = "\U'2510'"; DownHor = "\U'252C'";
  UpRight = "\U'2514'"; UpLeft = "\U'2518'"; UpHor = "\U'2534'";
VAR e: HUGEINT; i, c, x, y, xi, yi, j, s, hor, vert: INTEGER;
BEGIN
  e := 0; c := 0;
  x := Int32(k); y := Int32(SYSTEM.LSH(k, -32));
  hor := Dev.dev.adj; vert := N.vert;
  FOR i := 0 TO 8 DO
    xi := x + hor * (i MOD 3 - 1);
    yi := y + vert * (i DIV 3 - 1);
    IF i # 4 THEN e := e * 16 END;
    IF (xi >= 0) & (yi >= 0) THEN
      j := Find(Key(yi, xi));
      IF j >= 0 THEN
        s := C.Cbits(chars[j]);
        IF s = Bar() THEN
          IF i = 4 THEN c := 1 ELSE INC(e, 1) END
        ELSIF s = Dash() THEN
          IF i = 4 THEN c := 2 ELSE INC(e, 2) END
        ELSIF i = 4 THEN RETURN
        END
      END
    END
  END;
  IF e = 00002010H THEN DrawAt(x, y, DownRight)
  ELSIF e = 00020010H THEN DrawAt(x, y, DownLeft)
  ELSIF e = 00022010H THEN DrawAt(x, y, DownHor)
  ELSIF (e = 11012220H) OR (e = 22202000H) OR (e = 01002200H)
      OR (e = 01002220H) OR (e = 01002000H) THEN DrawAt(x, y, UpRight)
  ELSIF (e = 01121222H) OR (e = 01020000H) THEN DrawAt(x, y, UpLeft)
  ELSIF (e = 11022000H) OR (e = 01122000H) OR (e = 01022000H) THEN
    DrawAt(x, y, UpHor)
  ELSIF (e = 00020001H) OR (e = 02220001H) OR (e = 00120001H)
      OR (e = 01220001H) OR (e = 11220001H) OR (e = 10020001H)
      OR (e = 10010001H) THEN  (* "empty upper right" *)
    IF c = 2 THEN DrawAt(x + hor, y, DownLeft) END
  ELSIF e = 01020001H THEN
    DrawAt(x, y, UpHor);
    DrawAt(x + hor, y, DownLeft)
  ELSIF (e = 00002100H) OR (e = 00102100H) OR (e = 00101100H) THEN
    (* "empty upper left" *)
    IF c = 2 THEN DrawAt(x - hor, y, DownRight) END
  END
END CheckCorner;

(* npic: the picture's corners drawn, in its places' order, and the
   characters forgotten; a new picture begun if start, on lp or in
   UTF-8 *)
PROCEDURE Npic*(start: BOOLEAN);
VAR j: INTEGER;
BEGIN
  ndraw := start & (Dev.dev.lp OR Dev.dev.utf8);
  FOR j := 0 TO n - 1 DO CheckCorner(keys[j]) END;
  n := 0
END Npic;

(* mainloop's: .PS begins a picture, and a .do in one ends it at the
   next line. The C's .do then isn't read as -x's .do but as a request
   named do, which there is none of, so it does nothing else; here it is
   -x's .do as well, as it is out of a picture and in groff (#2b,
   PLAN.md, Phase 9.1, chunk 4) *)
PROCEDURE Request(j: INTEGER): BOOLEAN;
BEGIN
  IF j = C.Pair(ORD("P"), ORD("S")) THEN Npic(TRUE); RETURN TRUE
  ELSIF ndraw & (j = C.Pair(ORD("d"), ORD("o"))) THEN ndo := TRUE
  END;
  RETURN FALSE
END Request;

(* mainloop's, at each line *)
PROCEDURE NextLine;
BEGIN
  IF ndo THEN ndo := FALSE; Npic(FALSE) END
END NextLine;

(* nroff's: the pictures on *)
PROCEDURE Init*;
BEGIN
  T.picRequest := Request; T.picNextLine := NextLine
END Init;

BEGIN
  ndraw := FALSE; ndo := FALSE; n := 0;
  NEW(keys, 64); NEW(chars, 64)
END TroffPic.
