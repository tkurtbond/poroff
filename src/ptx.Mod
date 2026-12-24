MODULE ptx;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* ptx: a permuted index of the lines of a file, as .xx lines for the
   ptx macros, each line once for every word in it that is not in the
   ignore file (or that is in the only file), sorted by that word.

   Ported from heirloom-doctools' ptx/ptx.c (all of it), at 2e9b0c6,
   under its licence, Caldera International's
   (LICENSE.d/CALDERA.LICENSE). Its header:

	from Unix 7th Edition /usr/src/cmd/ptx.c
	Changes by Gunnar Ritter, Freiburg i. Br., Germany, November 2005.
	Copyright(C) Caldera International Inc. 2001-2002. All rights
	reserved.

	Sccsid @(#)/usr/ucb/ptx.sl	1.5 (gritter) 11/6/05

   What the C does, which this keeps (PLAN.md, Phase 16.1):
   - ptx [-t] [-f] [-r] [-w width] [-g gap] [-i ignore | -o only]
     [-b breaks] [input [output]]: options come first, each its own
     argument, and only its second character counts ("-tf" is -t); an
     unknown one is reported ("Illegal argument: x") and passed over.
     -t makes the width 100 unless -w gave one; -w 0 (or a width that
     isn't a number) is "Wrong width:", -i after -o and -o after -i
     are errors. More than two files are "Too many filenames".
   - Messages go to standard error, with no name before them; an error
     exits 1. The output file is made before the others are opened.
   - Words are separated by the break characters, space, tab, newline
     and those of -b's file (its newline too); the ignore or only file
     (eign by default) is a list of words separated by them, compared
     with the line's with upper case made lower (iswupper, towlower).
     With -r the first word of each line is its reference, never
     permuted, and written after the .xx line's four fields.
   - Leading white space and blank lines are skipped, and trailing
     white space dropped (iswspace).
   - Input is decoded as glibc's mbrtowc decodes UTF-8, a sequence it
     refuses dropped whole: a byte from 80H to C1H or FEH or FFH at
     once, a sequence at the first byte that doesn't continue it, and
     one that is complete but overlong, a surrogate or beyond 10FFFFH.
   - The permutations are sorted as sort -d [-f] -t<DEL> +0 -1 +1 sorts
     them, and each is cut to fit the width as getsort cuts it.

   What poroff does differently (PLAN.md, Phase 16.1, the user's
   choices of 2026-12-16):
   - A tab in the input is a space (#1b): the C's "c = ' '; break;"
     stores nothing, so "fox<TAB>jumps" was "foxjumps".
   - A last line with no newline is read as if it had one (#2b), and so
     is a last word of the ignore or only file with no break after it;
     the C drops both.
   - The permutations are sorted in the process, with no temporary
     file and no sort run (#3b): as GNU sort sorts them in C.UTF-8
     (Fedora's, with its multibyte patch), -d keeping only blanks
     (iswblank) and letters and digits (iswalnum), -f making every
     letter a capital (towupper), the keys compared by code point, and
     lines whose keys are the same compared whole.
   - An option missing its argument says "Missing argument: -w" and
     exits 1 (#4a); the C reads past its arguments, so -w and -g
     crash, -i and -o open a null name, and -b is passed over.
   - No limit on the words of the ignore or only file (#5b): the C
     stops at 2048 words or about 245,000 characters ("Too many
     words").
   - The line buffer grows as it needs to, where the C's realloc
     counts bytes for wchar_t's (a line of 50 characters or more
     overruns it) and getsort writes the longer sorted line into it;
     a place before a sorted line, which the C reads when the width
     leaves no room for text (-w 3, -w -5), is taken as no character
     (decision 11). Its isspace on a wide character is iswspace.
   - SIGPIPE and the other signals are not caught: the C caught them
     to remove its temporary file, and exits with the signal's number
     as its status. *)

IMPORT S := RoffStrings, RoffInput, RoffOut, RoffDiag, RoffArgs, RoffData,
  RoffCtype, Unicode, Utf8, UnixFiles, UnixErrors;

CONST
  Tilde = 7FH;	(* the C's TILDE, between a permutation's two parts *)
  Eof = -1;
  MaxRune = 10FFFFH;
  SetBits = MAX(SET) + 1;

TYPE
  Runes = POINTER TO ARRAY OF INTEGER;
  (* a permutation, the line the C writes for sort, and its keys *)
  Perm = POINTER TO PermDesc;
  PermDesc = RECORD
    text: Runes; len: LONGINT;	(* the line, without its newline *)
    key1, key2: Runes; len1, len2: LONGINT	(* as -d and -f make them *)
  END;
  Perms = POINTER TO ARRAY OF Perm;
  Word = POINTER TO WordDesc;
  WordDesc = RECORD
    r: Runes; n: LONGINT;
    next: Word
  END;
  Words = POINTER TO ARRAY OF Word;

VAR
  breaks: ARRAY (MaxRune + 1) DIV SetBits + 1 OF SET;
  words: Words; nwords: LONGINT;	(* the ignore or only file's *)
  ignore, only, rflag, fold: BOOLEAN;
  llen, gap, gutter, halflen: INTEGER;
  wlen: BOOLEAN;	(* -w was given *)
  line: Runes; linelen: LONGINT;	(* the input line *)
  perms: Perms; nperms: LONGINT;
  outFd: LONGINT;	(* the output file's, or -1 *)

(* glibc's mbrtowc, as the C's GETC uses it *)

(* The next character of r, or Eof *)
PROCEDURE GetC(r: RoffInput.Reader): INTEGER;
  VAR ch: CHAR; c, n, need, min: INTEGER;
BEGIN
  LOOP
    IF ~RoffInput.Read(r, ch) THEN RETURN Eof END;
    c := ORD(ch);
    IF c < 80H THEN RETURN c END;
    IF (c >= 0C2H) & (c <= 0DFH) THEN need := 1; min := 80H; c := c - 0C0H
    ELSIF (c >= 0E0H) & (c <= 0EFH) THEN need := 2; min := 800H; c := c - 0E0H
    ELSIF (c >= 0F0H) & (c <= 0F7H) THEN need := 3; min := 10000H; c := c - 0F0H
    ELSIF (c >= 0F8H) & (c <= 0FBH) THEN need := 4; min := 200000H; c := c - 0F8H
    ELSIF (c >= 0FCH) & (c <= 0FDH) THEN need := 5; min := 4000000H; c := c - 0FCH
    ELSE need := -1	(* refused at once: dropped *)
    END;
    IF need > 0 THEN
      LOOP
        IF ~RoffInput.Read(r, ch) THEN RETURN Eof END;
        n := ORD(ch);
        IF (n < 80H) OR (n > 0BFH) THEN EXIT END;	(* all dropped *)
        c := c * 40H + n - 80H; DEC(need);
        IF need = 0 THEN
          IF (c >= min) & ((c < 0D800H) OR (c > 0DFFFH)) & (c <= MaxRune) THEN
            RETURN c
          END;
          EXIT
        END
      END
    END
  END
END GetC;

(* r written as UTF-8, as the C's PUTC (wctomb) writes it *)
PROCEDURE PutC(r: INTEGER);
  VAR b: ARRAY 4 OF CHAR; i, j: LONGINT;
BEGIN
  IF r = 0 THEN RoffOut.Char(0X)
  ELSE
    i := 0;
    IF Utf8.Encode(r, b, i) THEN
      FOR j := 0 TO i - 1 DO RoffOut.Char(b[j]) END
    END
  END
END PutC;

(* The character classes *)

(* iswspace, as glibc's C.UTF-8 has it *)
PROCEDURE IsSpace(r: INTEGER): BOOLEAN;
BEGIN
  RETURN (r = 20H) OR (r >= 9) & (r <= 0DH) OR (r = 1680H) OR
    (r >= 2000H) & (r <= 2006H) OR (r >= 2008H) & (r <= 200AH) OR
    (r = 2028H) OR (r = 2029H) OR (r = 205FH) OR (r = 3000H)
END IsSpace;

(* iswblank, as glibc's C.UTF-8 has it: iswspace without the line and
   paragraph ends *)
PROCEDURE IsBlank(r: INTEGER): BOOLEAN;
BEGIN
  RETURN IsSpace(r) & ((r < 0AH) OR (r > 0DH)) & (r # 2028H) & (r # 2029H)
END IsBlank;

(* iswupper(c) ? towlower(c) : c *)
PROCEDURE Lower(r: INTEGER): INTEGER;
BEGIN
  IF RoffCtype.IsUpper(r) THEN RETURN RoffCtype.ToLower(r) END;
  RETURN r
END Lower;

PROCEDURE IsBreak(r: INTEGER): BOOLEAN;
BEGIN
  RETURN (r >= 0) & (r <= MaxRune) & ((r MOD SetBits) IN breaks[r DIV SetBits])
END IsBreak;

PROCEDURE SetBreak(r: INTEGER);
BEGIN
  INCL(breaks[r DIV SetBits], r MOD SetBits)
END SetBreak;

(* Messages, as the C's msg and diag *)

PROCEDURE Msg(s-, arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String(s); RoffDiag.Char(" ");
  RoffDiag.String(arg); RoffDiag.Ln; RoffDiag.End
END Msg;

PROCEDURE Diag(s-, arg-: ARRAY OF CHAR);
BEGIN
  Msg(s, arg); RoffDiag.Exit(1)
END Diag;

(* The ignore or only file's words, in a hash table in place of the
   C's 2048 slots (#5b) *)

PROCEDURE Hash(r: Runes; from, n: LONGINT): LONGINT;
  VAR h, i: LONGINT;
BEGIN
  h := 0;
  FOR i := from TO from + n - 1 DO h := (h * 31 + r[i]) MOD 1000000007 END;
  RETURN h
END Hash;

(* Whether the word r[from, from + n), its case made lower, is in the
   table *)
PROCEDURE Known(r: Runes; from, n: LONGINT): BOOLEAN;
  VAR w: Word; i: LONGINT; low: Runes;
BEGIN
  NEW(low, n + 1);
  FOR i := 0 TO n - 1 DO low[i] := Lower(r[from + i]) END;
  w := words[Hash(low, 0, n) MOD LEN(words^)];
  WHILE w # NIL DO
    IF w.n = n THEN
      i := 0;
      WHILE (i < n) & (w.r[i] = low[i]) DO INC(i) END;
      IF i = n THEN RETURN TRUE END
    END;
    w := w.next
  END;
  RETURN FALSE
END Known;

PROCEDURE Store(r: Runes; n: LONGINT);
  VAR w, next: Word; old: Words; i, h: LONGINT;
BEGIN
  IF nwords >= 2 * LEN(words^) THEN
    old := words; NEW(words, 4 * LEN(old^));
    FOR i := 0 TO LEN(old^) - 1 DO
      w := old[i];
      WHILE w # NIL DO
        next := w.next; h := Hash(w.r, 0, w.n) MOD LEN(words^);
        w.next := words[h]; words[h] := w; w := next
      END
    END
  END;
  NEW(w); NEW(w.r, n + 1); w.n := n;
  FOR i := 0 TO n - 1 DO w.r[i] := r[i] END;
  h := Hash(w.r, 0, n) MOD LEN(words^);
  w.next := words[h]; words[h] := w; INC(nwords)
END Store;

(* The words of r, made lower case, as the C reads xfile: an empty one
   matches no word and is not kept *)
PROCEDURE ReadWords(r: RoffInput.Reader);
  VAR c: INTEGER; w, b: Runes; n, i: LONGINT;
BEGIN
  NEW(w, 64); n := 0;
  LOOP
    c := GetC(r);
    IF (c = Eof) OR IsBreak(c) THEN
      IF n > 0 THEN Store(w, n) END;
      n := 0;
      IF c = Eof THEN EXIT END
    ELSE
      IF n = LEN(w^) THEN
        NEW(b, 2 * n); FOR i := 0 TO n - 1 DO b[i] := w[i] END; w := b
      END;
      w[n] := Lower(c); INC(n)
    END
  END
END ReadWords;

(* The input *)

PROCEDURE Grow(VAR r: Runes; n: LONGINT);
  VAR b: Runes; i: LONGINT;
BEGIN
  IF n > LEN(r^) THEN
    NEW(b, 2 * n);
    FOR i := 0 TO LEN(r^) - 1 DO b[i] := r[i] END;
    r := b
  END
END Grow;

(* The next line in line[0, linelen), white space skipped before it and
   dropped after it, as getline; FALSE at the end *)
PROCEDURE GetLine(r: RoffInput.Reader): BOOLEAN;
  VAR c: INTEGER;
BEGIN
  REPEAT c := GetC(r) UNTIL ~IsSpace(c);
  IF c = Eof THEN RETURN FALSE END;
  linelen := 0;
  LOOP
    IF (c = 0AH) OR (c = Eof) THEN EXIT END;	(* #2b: Eof as a newline *)
    IF c = 9 THEN c := 20H END;	(* #1b *)
    Grow(line, linelen + 1);
    line[linelen] := c; INC(linelen);
    c := GetC(r)
  END;
  WHILE IsSpace(line[linelen - 1]) DO DEC(linelen) END;
  RETURN TRUE
END GetLine;

(* The permutation of the line at the word beginning at strt, as
   putline writes it: the line from the word, a space, Tilde, then the
   line before the word *)
PROCEDURE PutLine(strt: LONGINT);
  VAR p: Perm; new: Perms; i, j: LONGINT;
BEGIN
  NEW(p); p.len := linelen + 2; NEW(p.text, p.len);
  j := 0;
  FOR i := strt TO linelen - 1 DO p.text[j] := line[i]; INC(j) END;
  p.text[j] := 20H; INC(j);
  p.text[j] := Tilde; INC(j);
  FOR i := 0 TO strt - 1 DO p.text[j] := line[i]; INC(j) END;
  IF nperms = LEN(perms^) THEN
    NEW(new, 2 * nperms);
    FOR i := 0 TO nperms - 1 DO new[i] := perms[i] END;
    perms := new
  END;
  perms[nperms] := p; INC(nperms)
END PutLine;

(* The line's permutations, as cmpline: each word not ignored, or each
   word in the only file *)
PROCEDURE CmpLine;
  VAR pchar, pstrt: LONGINT; known: BOOLEAN;
BEGIN
  pchar := 0;
  IF rflag THEN
    WHILE (pchar < linelen) & ~IsSpace(line[pchar]) DO INC(pchar) END
  END;
  WHILE pchar < linelen DO
    IF IsBreak(line[pchar]) THEN INC(pchar)
    ELSE
      pstrt := pchar;
      WHILE (pchar < linelen) & ~IsBreak(line[pchar]) DO INC(pchar) END;
      known := Known(line, pstrt, pchar - pstrt);
      IF known & ~ignore & only OR ~known & (ignore OR ~only) THEN
        PutLine(pstrt)
      END
    END
  END
END CmpLine;

(* The sort, as sort -d [-f] -t<DEL> +0 -1 +1 (#3b) *)

(* r[from, to) as the key -d and -f make of it *)
PROCEDURE Key(r: Runes; from, to: LONGINT; VAR k: Runes; VAR n: LONGINT);
  VAR i: LONGINT; c: INTEGER;
BEGIN
  NEW(k, to - from + 1); n := 0;
  FOR i := from TO to - 1 DO
    c := r[i];
    IF RoffCtype.IsAlnum(c) OR IsBlank(c) THEN
      IF fold & (c <= MaxRune) THEN c := Unicode.ToUpper(c) END;
      k[n] := c; INC(n)
    END
  END
END Key;

PROCEDURE MakeKeys(p: Perm);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < p.len) & (p.text[i] # Tilde) DO INC(i) END;
  Key(p.text, 0, i, p.key1, p.len1);
  IF i < p.len THEN INC(i) END;
  Key(p.text, i, p.len, p.key2, p.len2)
END MakeKeys;

(* -1, 0 or 1 as a[0, na) comes before b[0, nb), is the same, or comes
   after, by code point *)
PROCEDURE Compare(a: Runes; na: LONGINT; b: Runes; nb: LONGINT): INTEGER;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < na) & (i < nb) & (a[i] = b[i]) DO INC(i) END;
  IF (i < na) & (i < nb) THEN
    IF a[i] < b[i] THEN RETURN -1 ELSE RETURN 1 END
  ELSIF na < nb THEN RETURN -1
  ELSIF na > nb THEN RETURN 1
  ELSE RETURN 0
  END
END Compare;

PROCEDURE Before(a, b: Perm): BOOLEAN;
  VAR c: INTEGER;
BEGIN
  c := Compare(a.key1, a.len1, b.key1, b.len1);
  IF c = 0 THEN c := Compare(a.key2, a.len2, b.key2, b.len2) END;
  IF c = 0 THEN c := Compare(a.text, a.len, b.text, b.len) END;
  RETURN c < 0
END Before;

PROCEDURE Sort;
  VAR tmp: Perms; i: LONGINT;

  PROCEDURE Merge(lo, hi: LONGINT);
    VAR mid, i, j, k: LONGINT;
  BEGIN
    IF hi - lo < 2 THEN RETURN END;
    mid := (lo + hi) DIV 2;
    Merge(lo, mid); Merge(mid, hi);
    i := lo; j := mid; k := lo;
    WHILE (i < mid) & (j < hi) DO
      IF Before(perms[j], perms[i]) THEN tmp[k] := perms[j]; INC(j)
      ELSE tmp[k] := perms[i]; INC(i)
      END;
      INC(k)
    END;
    WHILE i < mid DO tmp[k] := perms[i]; INC(i); INC(k) END;
    WHILE j < hi DO tmp[k] := perms[j]; INC(j); INC(k) END;
    FOR k := lo TO hi - 1 DO perms[k] := tmp[k] END
  END Merge;

BEGIN
  FOR i := 0 TO nperms - 1 DO MakeKeys(perms[i]) END;
  IF nperms < 2 THEN RETURN END;
  NEW(tmp, nperms);
  Merge(0, nperms)
END Sort;

(* The output, as getsort *)

(* C's a / b, truncated toward 0 *)
PROCEDURE Quot(a, b: INTEGER): INTEGER;
BEGIN
  IF a >= 0 THEN RETURN a DIV b ELSE RETURN -((-a) DIV b) END
END Quot;

(* Writes the .xx lines of the sorted permutations *)
PROCEDURE GetSort;
  VAR buf: Runes; end, linep, tilde, ref, i, k, w,
    p1a, p1b, p2a, p2b, p3a, p3b, p4a, p4b: LONGINT;
    c: INTEGER; p: Perm;

  (* buf[i], or 0 for a place outside the line (decision 11) *)
  PROCEDURE Get(i: LONGINT): INTEGER;
  BEGIN
    IF (i < 0) OR (i >= end) THEN RETURN 0 END;
    RETURN buf[i]
  END Get;

  (* as rtrim: the end of a run of words in [a, c) no longer than d *)
  PROCEDURE RTrim(a, c, d: LONGINT): LONGINT;
    VAR b, x: LONGINT;
  BEGIN
    b := c; x := a + 1;
    WHILE (x <= c) & (x - a <= d) DO
      IF ((x = c) OR IsSpace(Get(x))) & ~IsSpace(Get(x - 1)) THEN b := x END;
      INC(x)
    END;
    IF (b < c) & ~IsSpace(Get(b)) THEN INC(b) END;
    RETURN b
  END RTrim;

  (* as ltrim: the start of a run of words in [c, b) no longer than d *)
  PROCEDURE LTrim(c, b, d: LONGINT): LONGINT;
    VAR a, x: LONGINT;
  BEGIN
    a := c; x := b - 1;
    WHILE (x >= c) & (b - x <= d) DO
      IF ~IsSpace(Get(x)) & ((x = c) OR IsSpace(Get(x - 1))) THEN a := x END;
      DEC(x)
    END;
    IF (a > c) & ~IsSpace(Get(a - 1)) THEN DEC(a) END;
    RETURN a
  END LTrim;

  PROCEDURE PutOut(from, to: LONGINT);
    VAR i: LONGINT;
  BEGIN
    FOR i := from TO to - 1 DO PutC(Get(i)) END
  END PutOut;

  PROCEDURE Space(i: LONGINT): LONGINT;
  BEGIN
    IF IsSpace(Get(i)) THEN RETURN 1 END;
    RETURN 0
  END Space;

BEGIN
  halflen := Quot(llen - gutter, 2);
  NEW(buf, 64);
  FOR k := 0 TO nperms - 1 DO
    p := perms[k];
    Grow(buf, 2 * p.len + 1);
    linep := 0; tilde := 0;
    FOR i := 0 TO p.len - 1 DO
      c := p.text[i];
      IF c = Tilde THEN tilde := linep
      ELSE
        IF c = ORD('"') THEN buf[linep] := c; INC(linep) END;	(* doubled *)
        buf[linep] := c; INC(linep)
      END
    END;
    end := linep;
    WHILE (linep > 0) & IsSpace(Get(linep - 1)) DO DEC(linep) END;
    ref := tilde;
    IF rflag THEN
      WHILE (ref < linep) & ~IsSpace(Get(ref)) DO INC(ref) END;
      IF ref < end THEN buf[ref] := 0 END;
      INC(ref)
    END;
    (* the -1 leaves room for the / that marks a cut *)
    p3a := 0; p3b := RTrim(p3a, tilde, halflen - 1);
    IF p3b - p3a > halflen - 1 THEN p3b := p3a + halflen - 1 END;
    p2b := linep; p2a := LTrim(ref, p2b, halflen - 1);
    IF p2b - p2a > halflen - 1 THEN p2a := p2b - halflen - 1 END;
    p1a := p3b + Space(p3b);
    w := halflen - (p2b - p2a) - gap;
    p1b := RTrim(p1a, tilde, w);
    IF p1b - p1a > w THEN p1b := p1a END;
    p4b := p2a - Space(p2a - 1);
    w := halflen - (p3b - p3a) - gap;
    p4a := LTrim(ref, p4b, w);
    IF p4b - p4a > w THEN p4a := p4b END;
    RoffOut.String('.xx "');
    PutOut(p1a, p1b);
    (* tilde - 1 for the space before Tilde *)
    IF (p1b # tilde - 1) & (p1a # p1b) THEN RoffOut.Char("/") END;
    RoffOut.String('" "');
    IF (p4a = p4b) & (p2a # ref) & (p2a # p2b) THEN RoffOut.Char("/") END;
    PutOut(p2a, p2b);
    RoffOut.String('" "');
    PutOut(p3a, p3b);
    IF (p1a = p1b) & (p3b + 1 # tilde) THEN RoffOut.Char("/") END;
    RoffOut.String('" "');
    IF (p1a = p1b) & (p4a # ref) & (p4a # p4b) THEN RoffOut.Char("/") END;
    PutOut(p4a, p4b);
    IF rflag THEN
      RoffOut.String('" ');
      i := tilde;
      WHILE (i < end) & (buf[i] # 0) DO PutC(buf[i]); INC(i) END;
      RoffOut.Ln
    ELSE
      RoffOut.Char('"'); RoffOut.Ln
    END
  END
END GetSort;

PROCEDURE CloseOutput;
BEGIN
  IF outFd >= 0 THEN UnixFiles.Close(outFd); outFd := -1 END
END CloseOutput;

VAR
  a, xfile, bfile, infile, outfile: S.String;
  arg, n: INTEGER;
  r: RoffInput.Reader; err: UnixErrors.Error; c: INTEGER;
  letter: CHAR;

(* The argument of the option at arg, which is passed (#4a) *)
PROCEDURE OptArg(): S.String;
BEGIN
  IF arg + 1 >= RoffArgs.count THEN
    Diag("Missing argument:", a^)
  END;
  INC(arg);
  RETURN RoffArgs.Get(arg)
END OptArg;

BEGIN
  ignore := FALSE; only := FALSE; rflag := FALSE; fold := FALSE;
  llen := 72; gap := 3; gutter := 3; wlen := FALSE;
  outFd := -1; RoffDiag.closeOutput := CloseOutput;
  xfile := RoffData.eign;
  bfile := NIL; infile := NIL; outfile := NIL;
  arg := 1;
  LOOP
    IF arg >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(arg);
    IF a[0] # "-" THEN EXIT END;
    letter := a[1];
    CASE letter OF
    | "r": rflag := TRUE
    | "f": fold := TRUE
    | "w":
      wlen := TRUE;
      a := OptArg(); llen := S.Atoi(a^, 0);
      IF llen = 0 THEN Diag("Wrong width:", a^) END
    | "t": IF ~wlen THEN llen := 100 END
    | "g": a := OptArg(); gap := S.Atoi(a^, 0); gutter := gap
    | "i":
      IF only THEN Diag("Only file already given.", "") END;
      xfile := OptArg(); ignore := TRUE
    | "o":
      IF ignore THEN Diag("Ignore file already given", "") END;
      xfile := OptArg(); only := TRUE
    | "b": bfile := OptArg()
    ELSE
      a := S.Sub(a^, 1, S.Length(a^) - 1); Msg("Illegal argument:", a^)
    END;
    INC(arg)
  END;
  n := RoffArgs.count - arg;
  IF n > 2 THEN Diag("Too many filenames", "")
  ELSIF n = 2 THEN
    infile := RoffArgs.Get(arg); outfile := RoffArgs.Get(arg + 1);
    IF ~UnixFiles.OpenWrite(outfile^, {UnixFiles.create, UnixFiles.truncate},
        1B6H, outFd, err) THEN
      outFd := -1;
      Diag("Cannot open output file:", outfile^)
    END;
    RoffOut.SetOutput(outFd)
  ELSIF n = 1 THEN infile := RoffArgs.Get(arg)
  END;

  (* the breaks: blank, tab, newline, and -b's *)
  SetBreak(20H); SetBreak(9); SetBreak(0AH);
  IF bfile # NIL THEN
    IF ~RoffInput.Open(bfile^, r, err) THEN
      Diag("Cannot open break char file", bfile^)
    END;
    c := GetC(r);
    WHILE c # Eof DO SetBreak(c); c := GetC(r) END;
    RoffInput.Close(r)
  END;

  NEW(words, 1024); nwords := 0;
  IF ~RoffInput.Open(xfile^, r, err) THEN Diag("Cannot open  file", xfile^) END;
  ReadWords(r);
  RoffInput.Close(r);

  IF infile # NIL THEN
    IF ~RoffInput.Open(infile^, r, err) THEN
      Diag("Cannot open data: ", infile^)
    END
  ELSE
    r := RoffInput.OpenStdin("")
  END;
  NEW(line, 256); NEW(perms, 256); nperms := 0;
  WHILE GetLine(r) DO CmpLine END;
  RoffInput.Close(r);
  Sort;
  GetSort;
  RoffDiag.Exit(0)
END ptx.
